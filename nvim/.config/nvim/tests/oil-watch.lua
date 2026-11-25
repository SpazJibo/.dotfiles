-- nvim --headless -u ~/.config/nvim/init.lua -l ~/.config/nvim/tests/oil-watch.lua
local root = vim.fn.expand('~/.hermes/cache/scratch/oil-watch-') .. vim.fn.getpid()
local ok, err = pcall(function()
  vim.fn.mkdir(root, 'p')
  vim.fn.writefile({ 'unchanged board content' }, root .. '/board.md')
  local oil = require('oil')
  assert(require('oil.config').watch_for_changes, 'Oil filesystem watcher is disabled')
  oil.open(root)
  local function has(name)
    for _, line in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
      if line:find(name, 1, true) then return true end
    end
    return false
  end
  assert(vim.wait(5000, function() return has('board.md') end, 20), 'Oil did not load fixture')
  vim.fn.mkdir(root .. '/boards', 'p')
  assert(vim.uv.fs_rename(root .. '/board.md', root .. '/boards/board.md'))
  assert(vim.wait(5000, function() return not has('board.md') and has('boards') end, 20), 'Oil still shows old file after external move')
  vim.fn.writefile({ 'external create' }, root .. '/created.md')
  assert(vim.wait(5000, function() return has('created.md') end, 20), 'Oil did not show externally created file')
  vim.fn.delete(root .. '/created.md')
  assert(vim.wait(5000, function() return not has('created.md') end, 20), 'Oil did not remove externally deleted file')
  assert(vim.fn.readfile(root .. '/boards/board.md')[1] == 'unchanged board content')
  print('PASS: live external move, create, and delete in Oil; contents preserved')
end)
vim.cmd('enew!')
vim.fn.delete(root, 'rf')
if not ok then io.stderr:write(tostring(err) .. '\n'); vim.cmd('cquit 1') end
vim.cmd('qa!')
