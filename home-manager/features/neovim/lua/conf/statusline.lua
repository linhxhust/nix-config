-- Adds the git branch and the language servers of the buffer to the default status line:
--   ✓ ready   … starting, busy, or slow to answer   ✗ not running
local M = {}

-- Shorter requests are not shown, or typing would make it flicker.
local SLOW_MS = 300
local BRANCH_LENGTH = 40
-- After this, a server that is not there is not going to start.
local START_MS = 10000

local requests = {} -- client id -> request id -> when it was sent
local progress = {} -- client id -> token -> true
local opened = {} -- buffer -> when its servers were started, until one of them stops

local function is_busy(id)
  if next(progress[id] or {}) then return true end
  for _, sent in pairs(requests[id] or {}) do
    if vim.uv.now() - sent >= SLOW_MS then return true end
  end
  return false
end

local servers = {} -- filetype -> names of the servers that are enabled for it
local function enabled_servers(filetype)
  if not servers[filetype] then
    servers[filetype] = vim.tbl_map(function(config)
      return config.name
    end, vim.lsp.get_configs({ enabled = true, filetype = filetype }))
  end
  return servers[filetype]
end

-- For the buffer of the window that the status line belongs to, or a short commit when no
-- branch is checked out
function M.branch()
  local head = vim.fn.FugitiveHead(7)
  if head == '' then return '' end
  if vim.fn.strchars(head) > BRANCH_LENGTH then
    head = vim.fn.strcharpart(head, 0, BRANCH_LENGTH - 1) .. '…'
  end
  return '\u{e0a0} ' .. head .. '  '
end

function M.lsp()
  local parts, running = {}, {}
  for _, client in ipairs(vim.lsp.get_clients({ bufnr = 0 })) do
    running[client.name] = true
    parts[#parts + 1] = client.name .. (is_busy(client.id) and ' …' or ' ✓')
  end
  if vim.bo.buftype == '' and vim.bo.filetype ~= '' then
    local since = opened[vim.api.nvim_get_current_buf()]
    local missing = since and vim.uv.now() - since < START_MS and ' …' or ' ✗'
    for _, name in ipairs(enabled_servers(vim.bo.filetype)) do
      if not running[name] then parts[#parts + 1] = name .. missing end
    end
  end
  if #parts == 0 then return '' end
  return (table.concat(parts, '  '):gsub('%%', '%%%%')) .. '  '
end

function M.setup()
  local group = vim.api.nvim_create_augroup('StatuslineLsp', { clear = true })
  local redraw = vim.schedule_wrap(function() vim.cmd('redrawstatus!') end)

  vim.api.nvim_create_autocmd('LspRequest', {
    group = group,
    callback = function(args)
      local id, request = args.data.client_id, args.data.request
      requests[id] = requests[id] or {}
      if request.type == 'pending' then
        requests[id][args.data.request_id] = vim.uv.now()
        vim.defer_fn(function()
          if (requests[id] or {})[args.data.request_id] then redraw() end
        end, SLOW_MS + 10)
      else
        local was_busy = is_busy(id)
        requests[id][args.data.request_id] = nil
        if was_busy then redraw() end
      end
    end,
  })
  vim.api.nvim_create_autocmd('LspProgress', {
    group = group,
    callback = function(args)
      local id, params = args.data.client_id, args.data.params
      progress[id] = progress[id] or {}
      local kind = type(params.value) == 'table' and params.value.kind
      progress[id][params.token] = kind ~= 'end' or nil
      if kind ~= 'report' then redraw() end
    end,
  })
  vim.api.nvim_create_autocmd('FileType', {
    group = group,
    callback = function(args)
      opened[args.buf] = vim.uv.now()
      vim.defer_fn(redraw, START_MS + 10)
    end,
  })
  vim.api.nvim_create_autocmd('LspAttach', { group = group, callback = redraw })
  vim.api.nvim_create_autocmd({ 'LspDetach', 'BufWipeout' }, {
    group = group,
    callback = function(args)
      opened[args.buf] = nil
      redraw()
    end,
  })

  -- The right side starts after the first %=
  local before, after = vim.o.statusline:match('^(.-%%=)(.*)$')
  if before then
    before = "%{v:lua.require('conf/statusline').branch()}" .. before
    vim.o.statusline = before .. "%{%v:lua.require('conf/statusline').lsp()%}" .. after
  end
end

return M
