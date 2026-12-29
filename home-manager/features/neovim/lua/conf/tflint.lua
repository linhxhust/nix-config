-- Shows the warnings of tflint for Terraform files, when a file is opened or saved.
--
-- Not with its language server: that drops the warnings of a directory when a file in another
-- one is opened, and does not name the rule, which one needs to turn it off in .tflint.hcl.
local M = {}

local CONFIG = '.tflint.hcl'

local namespace = vim.api.nvim_create_namespace('tflint')
local running = {} -- directory -> true, or 'again' when it has to run once more
local notified = {} -- problems that were shown already

local severities = {
  error = vim.diagnostic.severity.ERROR,
  warning = vim.diagnostic.severity.WARN,
  info = vim.diagnostic.severity.INFO,
}

local function notify_once(message)
  if notified[message] then return end
  notified[message] = true
  vim.notify('tflint: ' .. message, vim.log.levels.WARN)
end

-- tflint checks a directory at a time, so this is for all of its open files
local function show(dir, issues)
  local by_file = {}
  for _, issue in ipairs(issues) do
    local first, last = issue.range.start, issue.range['end']
    local file = vim.fs.normalize(vim.fs.joinpath(dir, issue.range.filename))
    by_file[file] = by_file[file] or {}
    table.insert(by_file[file], {
      lnum = math.max(first.line - 1, 0),
      col = math.max(first.column - 1, 0),
      end_lnum = math.max(last.line - 1, 0),
      end_col = math.max(last.column - 1, 0),
      severity = severities[issue.rule.severity] or vim.diagnostic.severity.WARN,
      source = 'tflint',
      code = issue.rule.name, -- shown in front of the message
      message = issue.message,
    })
  end
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    local file = vim.fs.normalize(vim.api.nvim_buf_get_name(buf))
    -- The lines of a file with changes may have moved. It is checked when it is saved.
    if vim.api.nvim_buf_is_loaded(buf) and vim.fs.dirname(file) == dir and not vim.bo[buf].modified then
      vim.diagnostic.set(namespace, buf, by_file[file] or {})
    end
  end
end

function M.run(dir)
  if running[dir] then
    running[dir] = 'again'
    return
  end
  running[dir] = true

  -- tflint itself only looks for it in the directory, and not in the ones above
  local command = { 'tflint', '--format=json' }
  local config = vim.fs.find(CONFIG, { path = dir, upward = true, stop = vim.uv.os_homedir() })[1]
  if config and not vim.env.TFLINT_CONFIG_FILE then
    table.insert(command, '--config=' .. config)
  end

  vim.system(command, { cwd = dir, text = true }, vim.schedule_wrap(function(result)
    local again = running[dir] == 'again'
    running[dir] = nil
    if again then return M.run(dir) end

    local ok, output = pcall(vim.json.decode, result.stdout)
    if not ok then return notify_once(vim.trim(result.stderr)) end
    for _, problem in ipairs(output.errors) do
      -- tofu-ls shows the ones with a position, which are syntax errors
      if not problem.range then notify_once(problem.message) end
    end
    show(dir, output.issues)
  end))
end

function M.setup()
  if vim.fn.executable('tflint') == 0 then return end
  vim.api.nvim_create_autocmd({ 'FileType', 'BufWritePost' }, {
    group = vim.api.nvim_create_augroup('Tflint', { clear = true }),
    callback = function(args)
      if vim.bo[args.buf].filetype ~= 'terraform' or vim.bo[args.buf].buftype ~= '' then return end
      local file = vim.fs.normalize(vim.api.nvim_buf_get_name(args.buf))
      if vim.uv.fs_stat(file) then M.run(vim.fs.dirname(file)) end
    end,
  })
end

return M
