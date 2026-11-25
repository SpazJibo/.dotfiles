-- Obsidian-compatible visual boards, with preservation and concurrent-edit guards.
local M = {}
local k = require('kanban')
k.setup({
  layout = { x_margin = 1, y_margin = 1, list_x_margin = 1, task_height = 5 },
  markdown = {
    header = { '---', 'kanban-plugin: board', 'tasks-plugin.ignore: true', '---' },
    footer = { '%% kanban:settings', '```', '{"kanban-plugin":"board"}', '```', '%%' },
  },
})
require('kanban-theme').setup(k)
local navigation = require('kanban-navigation')
navigation.setup(k)
require('kanban-preview').setup(k)

local snapshots = {}
local function path_key(path) return vim.fn.fnamemodify(vim.fn.expand(path), ':p') end
local function source_clean(path)
  local buf = vim.fn.bufnr(path)
  assert(buf == -1 or not vim.bo[buf].modified, 'Save Markdown edits before opening/saving this board')
end
local function model(lists)
  local result = {}
  for _, list in ipairs(lists) do
    local tasks = {}
    for _, task in ipairs(list.tasks) do
      -- Upstream inserts an empty UI card into empty columns; do not persist it.
      if task.check or table.concat(task.lines, ''):match('%S') then
        tasks[#tasks + 1] = { lines = vim.deepcopy(task.lines), check = task.check }
      end
    end
    result[#result + 1] = { title = list.title, tasks = tasks }
  end
  return result
end

local reader = require('kanban.markdown.reader')
local read = reader.read
reader.read = function(board, path)
  local key = path_key(path)
  source_clean(key)
  local disk = vim.fn.readfile(key)
  local first, footer
  for i, line in ipairs(disk) do
    if not first and line:match('^## ') then first = i end
    if line == '%% kanban:settings' then footer = i; break end
  end
  assert(first, 'No Kanban columns found')
  -- Upstream treats any non-card line as a continuation of the previous card and
  -- crashes (nil task) on notes above the first column. The header is preserved
  -- verbatim by our writer, so parse only the column section from a temp copy.
  local body = vim.list_slice(disk, first, footer and footer - 1 or #disk)
  local column, has_card = nil, false
  for i, line in ipairs(body) do
    local text = vim.trim(line)
    if text:match('^## ') then column, has_card = text:sub(4), false
    elseif text:match('^%- %[.%]') then has_card = true
    elseif text ~= '' and text ~= '***' and not text:match('^# .+$') and not has_card then
      error(('Board line %d in column "%s" is text before any card. Move it into a card or above the first ## column.')
        :format(first + i - 1, column), 0)
    end
  end
  local temp = vim.fn.tempname() .. '.md'
  assert(vim.fn.writefile(body, temp) == 0, 'Cannot stage board for reading')
  local ok, parsed = pcall(read, board, temp)
  vim.fn.delete(temp)
  if not ok then error(parsed, 0) end
  if parsed then
    snapshots[key] = {
      disk = disk, model = model(parsed.lists),
      header = vim.list_slice(disk, 1, first - 1),
      footer = footer and vim.list_slice(disk, footer) or {},
    }
  end
  return parsed
end

local writer = require('kanban.markdown.writer')
local write = writer.write
writer.write = function(board, path)
  local key = path_key(path)
  local saved = snapshots[key]
  if not saved then
    assert(vim.fn.filereadable(key) == 0, 'Refusing to overwrite a board not opened through the reader')
    return write(board, path) -- New boards use our metadata defaults.
  end
  source_clean(key)
  assert(vim.deep_equal(vim.fn.readfile(key), saved.disk),
    'Board changed externally; save refused. Use :KanbanDiscard, then reopen to load the latest version.')
  local current = model(board.items.lists)
  if vim.deep_equal(current, saved.model) then return end -- Preserve no-op saves byte-for-byte.
  local lines = vim.deepcopy(saved.header)
  for _, list in ipairs(current) do
    lines[#lines + 1] = '## ' .. list.title
    lines[#lines + 1] = ''
    for _, task in ipairs(list.tasks) do
      for i, line in ipairs(task.lines) do
        lines[#lines + 1] = i == 1 and ('- [' .. (task.check and 'x' or ' ') .. '] ' .. line) or ('\t' .. line)
      end
    end
    lines[#lines + 1] = ''
  end
  vim.list_extend(lines, saved.footer)
  local temp = key .. '.kanban-' .. vim.fn.getpid()
  assert(vim.fn.writefile(lines, temp) == 0, 'Cannot save temporary board')
  vim.fn.setfperm(temp, vim.fn.getfperm(key))
  local ok, err = vim.uv.fs_rename(temp, key)
  assert(ok, err)
  saved.disk, saved.model = lines, current
  local buf = vim.fn.bufnr(key)
  if buf ~= -1 then vim.api.nvim_buf_call(buf, function() vim.cmd('silent checktime') end) end
end

-- Buffer shown before the board's source note, recorded when the board opens.
local return_to = { source = nil, previous = -1 }

function M.open()
  if k.active then return end
  local path = vim.api.nvim_buf_get_name(0)
  source_clean(path)
  return_to.source, return_to.previous = vim.api.nvim_get_current_buf(), vim.fn.bufnr('#')
  local zen = require('snacks').zen
  if zen.win and zen.win:valid() then zen() end
  local ok, err = pcall(k.kanban_open, path)
  if not ok then k.active = false; error(err) end
end

vim.api.nvim_create_user_command('Kanban', M.open, { desc = 'View current note as a Kanban board' })
vim.keymap.set('n', '<leader>kb', M.open, { desc = 'Open current Kanban board' })
vim.api.nvim_create_user_command('KanbanDiscard', function()
  if not k.active then return end
  k.fn.tasks.close_all(k)
  k.fn.lists.close_all(k)
  k.fn.kwindow.close(k)
  k.active = false
  require('kanban.user_command').del()
end, { desc = 'Close visual board WITHOUT saving its edits' })

local function usable(buf)
  return buf > 0 and buf ~= return_to.source and vim.api.nvim_buf_is_valid(buf)
    and vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].filetype ~= 'kanban'
    and (vim.bo[buf].buflisted or vim.bo[buf].filetype == 'oil')
end

-- Discard the board, then show the previous buffer (or Oil when none is open).
function M.discard_and_return()
  if not k.active then return vim.notify('No Kanban board is open', vim.log.levels.INFO) end
  local source = return_to.source
  local dir = source and vim.api.nvim_buf_is_valid(source)
    and vim.fn.fnamemodify(vim.api.nvim_buf_get_name(source), ':p:h') or vim.fn.getcwd()
  vim.cmd('KanbanDiscard')
  if vim.api.nvim_win_get_config(0).relative ~= '' then
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      if vim.api.nvim_win_get_config(win).relative == '' then vim.api.nvim_set_current_win(win); break end
    end
  end
  local target = usable(return_to.previous) and return_to.previous or nil
  if not target then
    local infos = vim.fn.getbufinfo({ buflisted = 1 })
    table.sort(infos, function(a, b) return a.lastused > b.lastused end)
    for _, info in ipairs(infos) do
      if usable(info.bufnr) then target = info.bufnr; break end
    end
  end
  return_to.source, return_to.previous = nil, -1
  if target then vim.cmd.buffer(target) else require('oil').open(dir) end
  -- Unload the hidden, unchanged source so reopening it re-reads and re-renders the board.
  if source and vim.api.nvim_buf_is_valid(source) and not vim.bo[source].modified
    and #vim.fn.win_findbuf(source) == 0 then
    pcall(vim.api.nvim_buf_delete, source, {})
  end
end
vim.keymap.set('n', '<leader>kd', M.discard_and_return, { desc = 'Discard Kanban board and return to previous buffer' })

local group = vim.api.nvim_create_augroup('vault-kanban-view', { clear = true })
vim.api.nvim_create_autocmd('BufReadPost', {
  group = group, pattern = '*.md',
  callback = function(ev)
    -- A save reloads the source buffer; do not queue an automatic reopen on close.
    if k.active or navigation.opening_source then return end
    local lines = vim.api.nvim_buf_get_lines(ev.buf, 0, -1, false)
    if lines[1] ~= '---' then return end
    local board = false
    for i = 2, #lines do
      if lines[i] == '---' then break end
      if lines[i]:match('^kanban%-plugin:%s*board%s*$') or lines[i]:match('^kanban%-plugin:%s*basic%s*$') then board = true end
    end
    if not board then return end
    vim.schedule(function()
      if vim.api.nvim_get_current_buf() == ev.buf and not k.active and not vim.bo[ev.buf].modified then M.open() end
    end)
  end,
})
require('kanban-safety').setup(k)
return M
