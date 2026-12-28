-- blink.cmp source for references in OpenTofu files: variables, locals, resources, data sources,
-- modules and their outputs. tofu-ls has them as well, but not in a resource when it does not
-- have the schema of the provider, which it only gets after `tofu init`.
local tofu = require 'conf/tofu'
local Kind = vim.lsp.protocol.CompletionItemKind

local M = {}

-- Whether the end of the text is code: not a comment, nor a string outside of ${ }
local function is_code(text)
  local stack = {} -- '"' for a string, '{' for braces and ${ }
  local i = 1
  while i <= #text do
    local char, two = text:sub(i, i), text:sub(i, i + 1)
    if stack[#stack] == '"' then
      if char == '\\' then
        i = i + 1
      elseif text:sub(i, i + 2) == '$${' or text:sub(i, i + 2) == '%%{' then
        i = i + 2
      elseif two == '${' or two == '%{' then
        stack[#stack + 1] = '{'
        i = i + 1
      elseif char == '"' then
        stack[#stack] = nil
      end
    elseif char == '#' or two == '//' then
      return false
    elseif char == '"' or char == '{' then
      stack[#stack + 1] = char
    elseif char == '}' then
      stack[#stack] = nil
    end
    i = i + 1
  end
  return stack[#stack] ~= '"'
end

local blocks = {
  { '^%s*variable%s+"([^"]+)"%s*{', 'var.%s', Kind.Variable },
  { '^%s*module%s+"([^"]+)"%s*{', 'module.%s', Kind.Module },
  { '^%s*resource%s+"([^"]+)"%s+"([^"]+)"%s*{', '%s.%s', Kind.Struct },
  { '^%s*data%s+"([^"]+)"%s+"([^"]+)"%s*{', 'data.%s.%s', Kind.Struct },
  { '^%s*ephemeral%s+"([^"]+)"%s+"([^"]+)"%s*{', 'ephemeral.%s.%s', Kind.Struct },
}

-- The source of a block or a local, to show next to the menu
local function excerpt(lines, first)
  local depth = 0
  local last = first
  for lnum = first, math.min(first + 14, #lines) do
    depth = depth + tofu.depth_change(lines[lnum])
    last = lnum
    if depth <= 0 then break end
  end
  return table.concat(lines, '\n', first, last)
end

-- Everything in a directory that an expression can refer to
local function references(dir)
  local found = {}
  local function add(label, kind, lines, lnum)
    found[#found + 1] = { label = label, kind = kind, source = excerpt(lines, lnum) }
  end
  for _, path in ipairs(tofu.files(dir)) do
    local lines = tofu.read_lines(path)
    local depth -- in a locals block
    for lnum, line in ipairs(lines) do
      if line:match('^%s*locals%s*{') then
        depth = tofu.depth_change(line)
        if depth <= 0 then depth = nil end
      elseif depth then
        local name = depth == 1 and line:match('^%s*([%a_][%w_-]*)%s*=')
        if name then add('local.' .. name, Kind.Constant, lines, lnum) end
        depth = depth + tofu.depth_change(line)
        if depth <= 0 or line:match('^}') then depth = nil end
      else
        for _, block in ipairs(blocks) do
          local a, b = line:match(block[1])
          if a then add(block[2]:format(a, b), block[3], lines, lnum) end
        end
      end
    end
  end
  return found
end

local function outputs(dir, prefix)
  local found = {}
  for _, path in ipairs(tofu.files(dir)) do
    local lines = tofu.read_lines(path)
    for lnum, line in ipairs(lines) do
      local name = line:match('^%s*output%s+"([^"]+)"%s*{')
      if name then
        found[#found + 1] = { label = prefix .. name, kind = Kind.Field, source = excerpt(lines, lnum) }
      end
    end
  end
  return found
end

-- What can replace the reference that ends at `col`, and the column where that starts
function M.find(path, line, col)
  local before = line:sub(1, col)
  if not is_code(before) then return {}, col end
  local dir = vim.fs.dirname(path)

  local start, base, name = before:match('()%f[%w_-](module%.([%w_-]+)%.)[%w_-]*$')
  if not start then
    start, base, name = before:match('()%f[%w_-](module%.([%w_-]+)%b[]%.)[%w_-]*$')
  end
  if start then
    local target = tofu.module_dir(dir, name)
    local exists = target and vim.fn.isdirectory(target) == 1
    return exists and outputs(target, base) or {}, start - 1
  end

  local typed
  start, typed = before:match('()([%w_.-]*)$')
  base = typed:match('^.*%.') or ''
  -- Without a dot, only after something like `=` or `(`: a line starts with the name of an argument
  if base == '' and not before:sub(1, start - 1):match('[=(%[{,?:&|<>+*/!-]%s*$') then return {}, col end
  return vim.tbl_filter(function(item)
    return vim.startswith(item.label, base)
  end, references(dir)), start - 1
end

function M.new() return setmetatable({}, { __index = M }) end

function M:get_trigger_characters() return { '.' } end

function M:get_completions(ctx, callback)
  local row, col = ctx.cursor[1] - 1, ctx.cursor[2]
  local found, start = M.find(vim.api.nvim_buf_get_name(ctx.bufnr), ctx.line, col)
  callback({
    is_incomplete_forward = false,
    is_incomplete_backward = false,
    items = vim.tbl_map(function(item)
      return {
        label = item.label,
        kind = item.kind,
        documentation = { kind = 'markdown', value = '```terraform\n' .. item.source .. '\n```' },
        textEdit = {
          newText = item.label,
          range = { start = { line = row, character = start }, ['end'] = { line = row, character = col } },
        },
      }
    end, found),
  })
end

-- For the items of tofu-ls: leaves out those that this source has too
function M.without_duplicates(ctx, items)
  local ours = {}
  for _, item in ipairs((M.find(vim.api.nvim_buf_get_name(ctx.bufnr), ctx.line, ctx.cursor[2]))) do
    ours[item.label] = true
  end
  return vim.tbl_filter(function(item) return not ours[item.label] end, items)
end

return M
