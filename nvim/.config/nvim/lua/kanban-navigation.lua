-- Enter in a visual card opens its existing source task, never a title-derived filename.
local M = {}
local k
local function meaningful(task)
  return task.check or table.concat(task.lines, ''):match('%S') ~= nil
end

function M.jump()
  if not k or not k.active then return end
  local focus = k.fn.tasks.utils.get_focus(k)
  k.fn.tasks.save(k)
  local list = k.items.lists[focus.list_num]
  local task = list.tasks[focus.task_num]
  assert(meaningful(task), 'This is an empty card; add task text before jumping to its source')
  local ordinal = 0
  for i = 1, focus.task_num do
    if meaningful(list.tasks[i]) then ordinal = ordinal + 1 end
  end
  local path = vim.fn.fnamemodify(vim.fn.expand(k.kanban_md_path), ':p')
  -- Preserve active edits through the existing guarded save; refuse external conflicts.
  vim.cmd('KanbanSave')
  local lane, count, target = 0, 0, nil
  for row, line in ipairs(vim.fn.readfile(path)) do
    if line == '%% kanban:settings' then break end
    if line:match('^## ') then
      lane, count = lane + 1, 0
    elseif lane == focus.list_num then
      local check, text = line:match('^%s*%- %[(.)%] ?(.*)')
      if check and (check == 'x' or text:match('%S')) then
        count = count + 1
        if count == ordinal then target = row; break end
      end
    end
  end
  assert(target, 'Could not locate this card in the saved board; visual board remains open')
  M.opening_source = true
  local ok, err = pcall(function()
    vim.cmd('KanbanClose')
    vim.cmd.edit(vim.fn.fnameescape(path))
    vim.api.nvim_win_set_cursor(0, { target, 0 })
    vim.cmd('normal! zvzz')
  end)
  M.opening_source = false
  if not ok then error(err) end
end

function M.setup(board)
  k = board
  -- Both the upstream Enter mapping and :KanbanTaskDescription call this function.
  -- Replace the unsafe title-as-filename action without patching plugin checkout files.
  k.fn.description.add = M.jump
  vim.api.nvim_create_user_command('KanbanSource', M.jump, {
    force = true, desc = 'Save board and jump to the current card in source Markdown',
  })
end
return M
