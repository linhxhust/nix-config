-- Go to definition for OpenTofu, for what tofu-ls does not find:
--   - the directory of a module, from its `source` or its name
--   - an output of a module; tofu-ls stops at the module block
--   - an input of a module that is used by another module
--   - resources and data sources in a directory without `tofu init`, such as every child
--     module; tofu-ls needs the schema of the provider for those
-- It only reads the files, and leaves everything else to tofu-ls.
local M = {}

-- First words of a reference that are not a type of resource
local not_resources = {
  var = true, ['local'] = true, module = true, data = true, ephemeral = true,
  each = true, count = true, self = true, path = true, terraform = true, tofu = true,
}

local function tofu_files(dir)
  local files = {}
  for name, type in vim.fs.dir(dir) do
    if type ~= 'directory' and (name:match('%.tf$') or name:match('%.tofu$')) then
      files[#files + 1] = vim.fs.joinpath(dir, name)
    end
  end
  table.sort(files)
  return files
end

-- Prefers an open buffer, which can have changes that are not saved.
local function read_lines(path)
  local bufnr = vim.fn.bufnr(path)
  if bufnr ~= -1 and vim.api.nvim_buf_is_loaded(bufnr) then
    return vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  end
  return vim.fn.readfile(path)
end

-- How many blocks a line opens, less those it closes. Braces in strings and comments do not count.
local function depth_change(line)
  local code = line:gsub('"[^"]*"', ''):gsub('#.*', ''):gsub('//.*', '')
  return select(2, code:gsub('{', '')) - select(2, code:gsub('}', ''))
end

-- find_block(dir, 'resource', 'aws_vpc', 'main'): where the block starts, and its lines
local function find_block(dir, ...)
  local pattern = '^%s*' .. (...)
  for _, label in ipairs({ select(2, ...) }) do
    pattern = pattern .. '%s+"' .. vim.pesc(label) .. '"'
  end
  pattern = pattern .. '%s*{'
  for _, path in ipairs(tofu_files(dir)) do
    local lines = read_lines(path)
    for lnum, line in ipairs(lines) do
      if line:match(pattern) then
        return { path = path, lnum = lnum, col = #line:match('^%s*') }, lines
      end
    end
  end
end

local function is_relative(source)
  return source:match('^%.%.?/') or source == '.' or source == '..'
end

local function module_dir(dir, name)
  local block, lines = find_block(dir, 'module', name)
  if block then
    local depth = 0
    for lnum = block.lnum, #lines do
      local line = lines[lnum]
      local source = depth == 1 and line:match('^%s*source%s*=%s*"([^"]*)"')
        or lnum == block.lnum and line:match('{%s*source%s*=%s*"([^"]*)"')
      if source and is_relative(source) then
        return vim.fs.normalize(vim.fs.joinpath(dir, source))
      elseif source then
        break
      end
      depth = depth + depth_change(line)
      if depth <= 0 then break end
    end
  end

  -- Modules from a registry or git, which `tofu init` downloads
  local manifest = vim.fs.joinpath(dir, '.terraform/modules/modules.json')
  if vim.fn.filereadable(manifest) == 1 then
    local ok, content = pcall(vim.json.decode, table.concat(vim.fn.readfile(manifest), '\n'))
    for _, module in ipairs(ok and content.Modules or {}) do
      if module.Key == name then
        return vim.fs.normalize(vim.fs.joinpath(dir, module.Dir))
      end
    end
  end
end

local function open_module(dir)
  if not dir or vim.fn.isdirectory(dir) == 0 then return end
  for _, name in ipairs({ 'main.tf', 'main.tofu' }) do
    local path = vim.fs.joinpath(dir, name)
    if vim.fn.filereadable(path) == 1 then return { path = path, lnum = 1, col = 0 } end
  end
  return { path = tofu_files(dir)[1] or dir, lnum = 1, col = 0 }
end

-- The reference under the cursor as a list of names, without indexes such as [0] or ["a"], and
-- which of them the cursor is on. Inside of an index, it is the reference in there.
local function reference_at(line, col)
  local start = 1
  while true do
    local first, last = line:find('[%a_][%w_-]*', start)
    if not first or first > col then return end
    local names = { line:sub(first, last) }
    local index = col <= last and 1 or nil
    start = nil
    while true do
      local bracket, bracket_end = line:find('^%b[]', last + 1)
      local dot, name_end = line:find('^%.[%w_*-]+', last + 1)
      if bracket then
        if col > bracket and col < bracket_end then start = bracket + 1 end
        last = bracket_end
      elseif dot then
        local name = line:sub(dot + 1, name_end)
        if not name:match('^[%d*]+$') then
          names[#names + 1] = name
          if col >= dot and col <= name_end then index = #names end
        end
        last = name_end
      else
        break
      end
    end
    if index then return names, index end
    start = start or last + 1
  end
end

-- The name of the module block that directly contains the line after `above`
local function enclosing_module(above)
  local depth = 0
  for lnum = #above, 1, -1 do
    depth = depth + depth_change(above[lnum])
    if depth > 0 then return above[lnum]:match('^%s*module%s+"([^"]+)"') end
  end
end

-- Where the thing at a position is defined, or nil when that is up to tofu-ls. `above` has the
-- lines before `line`.
function M.find(path, line, col, above)
  local dir = vim.fs.dirname(path)

  local source = line:match('^%s*source%s*=%s*"([^"]*)"') or line:match('{%s*source%s*=%s*"([^"]*)"')
  if source and is_relative(source) then
    local target = vim.fs.normalize(vim.fs.joinpath(dir, source))
    if vim.fn.filereadable(target) == 1 then return { path = target, lnum = 1, col = 0 } end
    return open_module(target)
  end

  local module_name = line:match('^%s*module%s+"([^"]+)"')
  if module_name then return open_module(module_dir(dir, module_name)) end

  local input, equals = line:match('^%s*([%w_-]+)%s*()=')
  if input and col < equals then
    local parent = enclosing_module(above)
    local target = parent and module_dir(dir, parent)
    return target and vim.fn.isdirectory(target) == 1 and find_block(target, 'variable', input) or nil
  end

  local names, index = reference_at(line, col)
  if not names or not names[2] then return end
  if names[1] == 'module' then
    if index >= 3 then
      local target = module_dir(dir, names[2])
      return target and vim.fn.isdirectory(target) == 1 and find_block(target, 'output', names[3]) or nil
    end
    return (find_block(dir, 'module', names[2]))
  elseif (names[1] == 'data' or names[1] == 'ephemeral') and names[3] then
    return (find_block(dir, names[1], names[2], names[3]))
  elseif not not_resources[names[1]] then
    return (find_block(dir, 'resource', names[1], names[2]))
  end
end

function M.definition()
  local win = vim.api.nvim_get_current_win()
  local cursor = vim.api.nvim_win_get_cursor(win)
  local target = M.find(vim.api.nvim_buf_get_name(0), vim.api.nvim_get_current_line(), cursor[2] + 1,
    vim.api.nvim_buf_get_lines(0, 0, cursor[1] - 1, false))
  if not target then return vim.lsp.buf.definition() end

  -- Like the LSP does it, so that <c-o> and <c-t> go back
  vim.cmd("normal! m'")
  local from = { vim.api.nvim_get_current_buf(), cursor[1], cursor[2] + 1, 0 }
  vim.fn.settagstack(win, { items = { { tagname = vim.fn.expand('<cword>'), from = from } } }, 't')
  if target.path ~= vim.api.nvim_buf_get_name(0) then
    vim.cmd.edit(vim.fn.fnameescape(vim.fn.fnamemodify(target.path, ':.')))
  end
  vim.api.nvim_win_set_cursor(0, { target.lnum, target.col })
  vim.cmd('normal! zv')
end

function M.setup()
  -- An empty .tf file would otherwise be for a different program, TinyFugue.
  vim.filetype.add({ extension = { tf = 'terraform', tofu = 'terraform' } })

  vim.api.nvim_create_autocmd('FileType', {
    group = vim.api.nvim_create_augroup('TofuDefinition', { clear = true }),
    pattern = { 'terraform', 'terraform-vars' },
    callback = function(args)
      vim.keymap.set('n', 'gd', M.definition, { buffer = args.buf, desc = 'go to definition' })
      vim.keymap.set('n', 'gsd', function()
        vim.cmd('rightbelow vsplit')
        M.definition()
      end, { buffer = args.buf, desc = 'go to definition in split' })
    end,
  })
end

return M
