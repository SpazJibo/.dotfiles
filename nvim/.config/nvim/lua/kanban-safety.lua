-- Never let a foreign file buffer become a Kanban card's saved content.
local M = {}
local k

local function check_task(task)
  local buf = task.buf_nr
  if not buf then return end
  assert(vim.api.nvim_buf_is_valid(buf), 'Kanban card buffer disappeared; save refused. Use :KanbanDiscard.')
  assert(vim.api.nvim_buf_get_name(buf) == '' and vim.bo[buf].buftype == 'nofile'
    and vim.bo[buf].filetype == 'kanban',
    'A file replaced a Kanban card buffer; save refused to protect the board. Use :KanbanDiscard.')
  if task.win_id and vim.api.nvim_win_is_valid(task.win_id) then
    assert(vim.api.nvim_win_get_buf(task.win_id) == buf,
      'A file replaced a Kanban card window; save refused to protect the board. Use :KanbanDiscard.')
  end
end

function M.validate()
  if not k or not k.active or not k.items then return end
  for _, list in ipairs(k.items.lists or {}) do
    for _, task in ipairs(list.tasks) do check_task(task) end
  end
end

function M.selection_window()
  if not k or not k.active then return 0 end
  -- Telescope calls this after closing its picker, before opening the chosen file.
  -- Leave its original card float FIRST, then return the ordinary editing window.
  M.validate()
  local preview = package.loaded['kanban-preview']
  if preview then preview.close() end
  for _, list in ipairs(k.items.lists) do
    for _, task in ipairs(list.tasks) do
      if task.buf_nr then task.lines = vim.api.nvim_buf_get_lines(task.buf_nr, 0, -1, false) end
    end
  end
  require('kanban.markdown.writer').write(k, k.kanban_md_path)
  vim.cmd('KanbanDiscard') -- Already safely saved above; do not call task.save from a picker window.
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.api.nvim_win_get_config(win).relative == '' then
      vim.api.nvim_set_current_win(win)
      return win
    end
  end
  error('No normal editing window available; refusing to open a file in a card')
end

function M.setup(board)
  k = board
  if M.installed then return end
  M.installed = true
  local save = k.fn.tasks.save
  k.fn.tasks.save = function(...)
    M.validate()
    return save(...)
  end
  local writer = require('kanban.markdown.writer')
  local write = writer.write
  writer.write = function(...)
    M.validate()
    return write(...)
  end
end
return M
