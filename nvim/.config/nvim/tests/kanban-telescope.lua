-- nvim --headless -u ~/.config/nvim/init.lua -l ~/.config/nvim/tests/kanban-telescope.lua
local root = vim.fn.expand('~/.hermes/cache/scratch/kanban-telescope-') .. vim.fn.getpid()
local ok, err = pcall(function()
  vim.o.columns, vim.o.lines = 180, 55
  vim.fn.mkdir(root, 'p')
  local board = root .. '/Board.md'
  local target = root .. '/target.md'
  local original = { '---', 'kanban-plugin: board', 'tasks-plugin.ignore: true', '---', '', '## Backlog', '', '- [ ] Original card, never replace with target file', '', '## Done', '' }
  local target_text = { '# Unrelated note', 'THIS MUST NEVER BECOME A KANBAN CARD' }
  vim.fn.writefile(original, board)
  vim.fn.writefile(target_text, target)
  vim.cmd.edit(vim.fn.fnameescape(board))
  local k = require('kanban')
  assert(vim.wait(5000, function() return k.active and vim.bo.filetype == 'kanban' end, 20))
  local card = k.items.lists[1].tasks[1]
  vim.api.nvim_buf_set_lines(card.buf_nr, 0, -1, false, { 'Original card, never replace with target file — intentional unsaved edit' })
  require('telescope.builtin').find_files({ cwd = root, find_command = { 'rg', '--files', '--glob', 'target.md' }, previewer = false })
  local prompt = vim.api.nvim_get_current_buf()
  local picker = require('telescope.actions.state').get_current_picker(prompt)
  assert(vim.wait(5000, function() return picker.manager and picker.manager:num_results() == 1 end, 20), 'Telescope did not find fixture')
  picker:set_selection(picker:get_row(1))
  require('telescope.actions').select_default(prompt)
  vim.wait(100, function() return false end)
  assert(vim.api.nvim_buf_get_name(0) == target, 'Telescope did not open selected file')
  assert(vim.api.nvim_win_get_config(0).relative == '', 'Telescope opened a file INSIDE a Kanban card float')
  assert(not k.active, 'Board remained active after leaving for another file')
  local saved = table.concat(vim.fn.readfile(board), '\n')
  assert(saved:find('intentional unsaved edit', 1, true), 'Safe navigation lost legitimate card edits')
  assert(not saved:find('THIS MUST NEVER', 1, true), 'Unrelated file content replaced a card')
  assert(vim.deep_equal(vim.fn.readfile(target), target_text), 'Target note changed')
  vim.cmd.edit(vim.fn.fnameescape(board))
  assert(vim.wait(5000, function() return k.active and vim.bo.filetype == 'kanban' end, 20))
  local guarded_card = k.items.lists[1].tasks[1]
  local model_before = vim.deepcopy(guarded_card.lines)
  local disk_before = vim.fn.readfile(board)
  -- Simulate any non-Telescope command replacing a card window's buffer.
  local foreign = vim.fn.bufadd(target)
  vim.fn.bufload(foreign)
  vim.api.nvim_win_set_buf(guarded_card.win_id, foreign)
  local accepted = pcall(vim.cmd, 'KanbanSave')
  assert(not accepted, 'Saving a replaced card window was not blocked')
  assert(vim.deep_equal(guarded_card.lines, model_before), 'Foreign buffer mutated the card model before rejection')
  assert(vim.deep_equal(vim.fn.readfile(board), disk_before), 'Foreign buffer was saved to board')
  vim.api.nvim_win_set_buf(guarded_card.win_id, guarded_card.buf_nr)
  vim.cmd('KanbanDiscard')
  print('PASS: actual Telescope selection uses normal editor; intentional card edits preserved; foreign-buffer saves blocked before model mutation; selected note and board protected')
end)
vim.fn.delete(root, 'rf')
if not ok then io.stderr:write(tostring(err) .. '\n'); vim.cmd('cquit 1') end
vim.cmd('qa!')
