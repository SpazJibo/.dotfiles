-- nvim --headless -u ~/.config/nvim/init.lua -l ~/.config/nvim/tests/kanban-board.lua
local root = vim.fn.expand('~/.hermes/cache/scratch/kanban-test-') .. vim.fn.getpid()
local ok, err = pcall(function()
  assert(vim.fn.exists(':Kanban') == 2, 'Kanban integration is not installed')
  vim.o.columns, vim.o.lines = 180, 55
  vim.fn.mkdir(root, 'p')
  local source = vim.fn.expand('~/Documents/SpazVault/boards/rook-a-cyber-tale.md')
  local original = vim.fn.readfile(source)
  local copy = root .. '/Rook.md'
  vim.fn.writefile(original, copy)
  vim.cmd.edit(vim.fn.fnameescape(copy))
  local k = require('kanban')
  assert(vim.wait(5000, function() return k.active and k.items and #k.items.lists == 6 end, 20), 'Board did not auto-open into six columns')
  assert(vim.bo.filetype == 'kanban', 'Focus is not on a board card')
  vim.cmd('KanbanSave')
  assert(vim.deep_equal(vim.fn.readfile(copy), original), 'No-op save changed Rook board')
  local task = k.items.lists[1].tasks[1]
  local prior = task.lines[1]
  vim.api.nvim_set_current_win(task.win_id)
  vim.cmd('KanbanTaskToggleComplete')
  vim.cmd('KanbanSave')
  local saved = vim.fn.readfile(copy)
  local text = table.concat(saved, '\n')
  assert(text:find('tasks-plugin.ignore: true', 1, true), 'Ignore flag was lost')
  assert(text:find('title: rook-a-cyber-tale', 1, true), 'Frontmatter was lost')
  assert(text:find('{"kanban-plugin":"board","list-collapse":', 1, true), 'Obsidian board settings were lost')
  assert(text:find('- [x] ' .. prior, 1, true), 'Task completion or long description was lost')
  for _, line in ipairs(original) do
    if line:match('^%- %[[ x]%] ') and not line:find(prior, 1, true) then
      assert(text:find(line, 1, true), 'Unrelated card changed: ' .. line:sub(1, 80))
    end
  end
  vim.cmd('KanbanClose')
  vim.wait(150, function() return false end)
  assert(not k.active, 'Closing the board unexpectedly reopened it')
  assert(vim.api.nvim_buf_get_name(0) == copy, 'Closing board did not return to source Markdown')
  vim.cmd('Kanban')
  assert(k.active, 'Manual board reopen failed')
  vim.cmd('KanbanTakeRight')
  vim.cmd('KanbanSave')
  local section, moved
  for _, line in ipairs(vim.fn.readfile(copy)) do
    section = line:match('^## (.*)') or section
    if line:find(prior, 1, true) then moved = section end
  end
  assert(moved == 'Next', 'Moving a card right did not persist in the next column')
  vim.fn.writefile({ 'concurrent external edit' }, copy, 'a')
  local conflict = pcall(vim.cmd, 'KanbanSave')
  assert(not conflict, 'Kanban overwrote a concurrent external edit')
  assert(vim.fn.readfile(copy)[#vim.fn.readfile(copy)] == 'concurrent external edit')
  assert(vim.deep_equal(vim.fn.readfile(source), original), 'Real board was modified during tests')
  print('PASS: real-board copy auto-opens; no-op exact preservation; completion, metadata, settings, links and other cards preserved; concurrent edit blocked; real board untouched')
end)
vim.fn.delete(root, 'rf')
if not ok then io.stderr:write(tostring(err) .. '\n'); vim.cmd('cquit 1') end
vim.cmd('qa!')
