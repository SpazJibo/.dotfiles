-- nvim --headless -u ~/.config/nvim/init.lua -l ~/.config/nvim/tests/kanban-source.lua
local root = vim.fn.expand('~/.hermes/cache/scratch/kanban-source-') .. vim.fn.getpid()
local ok, err = pcall(function()
  vim.o.columns, vim.o.lines = 180, 55
  vim.fn.mkdir(root, 'p')
  local source = vim.fn.expand('~/Documents/SpazVault/boards/rook-a-cyber-tale.md')
  local original = vim.fn.readfile(source)
  local copy = root .. '/Kanban Source Test.md'
  vim.fn.writefile(original, copy)
  vim.cmd.edit(vim.fn.fnameescape(copy))
  local k = require('kanban')
  assert(vim.wait(5000, function() return k.active and vim.bo.filetype == 'kanban' end, 20))
  local card
  for _, list in ipairs(k.items.lists) do
    for _, task in ipairs(list.tasks) do
      if task.lines[1] and task.lines[1]:find('ROOK-005', 1, true) then card = task end
    end
  end
  assert(card and card.win_id and vim.api.nvim_win_is_valid(card.win_id))
  vim.api.nvim_set_current_win(card.win_id)
  local expected
  for row, line in ipairs(original) do
    if line:match('^%- %[') and line:find('**ROOK-005', 1, true) then expected = row end
  end
  local entered, problem = pcall(vim.cmd, 'KanbanTaskDescription') -- The command bound to Enter.
  assert(entered, 'Enter failed on a wiki-link card: ' .. tostring(problem))
  assert(not k.active and vim.api.nvim_buf_get_name(0) == copy, 'Enter did not leave board for source Markdown')
  assert(vim.api.nvim_win_get_cursor(0)[1] == expected, 'Jump did not land on exact selected task')
  assert(vim.deep_equal(vim.fn.readfile(copy), original), 'Source jump rewrote unchanged board')
  assert(vim.fn.isdirectory(root .. '/tasks') == 0, 'Jump created an unwanted description folder')
  assert(vim.deep_equal(vim.fn.readfile(source), original), 'Actual user board changed')

  local duplicate = '**Same task** — [[notes/Review|Open reference]]'
  local other = root .. '/Duplicate Cards.md'
  local fixture = { '---', 'kanban-plugin: board', '---', '', '## Backlog', '', '- [ ] ' .. duplicate, '- [ ] ' .. duplicate, '', '## Next', '', '- [ ] ' .. duplicate }
  vim.fn.writefile(fixture, other)
  k.kanban_open(other) -- Source is not already loaded: jumping must not auto-reopen it.
  vim.api.nvim_set_current_win(k.items.lists[1].tasks[2].win_id)
  vim.v.errmsg = ''
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes('<CR>', true, false, true), 'xt', false)
  vim.wait(100, function() return false end)
  assert(vim.v.errmsg == '', 'Enter key raised an error: ' .. vim.v.errmsg)
  assert(not k.active and vim.api.nvim_buf_get_name(0) == other, 'Enter did not open previously unloaded source')
  local occurrences, expected_duplicate = 0, nil
  for row, line in ipairs(fixture) do
    if line == '- [ ] ' .. duplicate then occurrences = occurrences + 1; if occurrences == 2 then expected_duplicate = row end end
  end
  assert(vim.api.nvim_win_get_cursor(0)[1] == expected_duplicate, 'Jump selected wrong duplicate task')
  vim.cmd('Kanban')
  local next_card = k.items.lists[2].tasks[1]
  vim.api.nvim_set_current_win(next_card.win_id)
  local edited = duplicate .. ' — unsaved card edit'
  vim.api.nvim_buf_set_lines(next_card.buf_nr, 0, -1, false, { edited })
  vim.cmd('KanbanSource')
  assert(vim.api.nvim_get_current_line() == '- [ ] ' .. edited, 'Unsaved active card edit was not saved before jumping')
  vim.cmd('Kanban')
  vim.fn.writefile({ 'external edit' }, other, 'a')
  assert(not pcall(vim.cmd, 'KanbanSource'), 'Source jump overwrote external changes')
  assert(k.active, 'Failed source jump closed the visual board')
  vim.cmd('KanbanDiscard')
  print('PASS: ROOK-005 source jump; Enter key; duplicate-card disambiguation; unloaded source; unsaved card edit preservation; concurrent-edit refusal; no description files or real-board changes')
end)
vim.fn.delete(root, 'rf')
if not ok then io.stderr:write(tostring(err) .. '\n'); vim.cmd('cquit 1') end
vim.cmd('qa!')
