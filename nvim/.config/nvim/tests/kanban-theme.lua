-- nvim --headless -u ~/.config/nvim/init.lua -l ~/.config/nvim/tests/kanban-theme.lua
local ok, err = pcall(function()
  vim.o.columns, vim.o.lines = 180, 55
  local path = vim.fn.expand('~/Documents/SpazVault/boards/rook-a-cyber-tale.md')
  local original = vim.fn.readfile(path)
  vim.cmd.edit(vim.fn.fnameescape(path))
  local k = require('kanban')
  assert(vim.wait(5000, function() return k.active and vim.bo.filetype == 'kanban' end, 20))
  local c = require('tokyonight.colors').setup()
  local function color(s) return tonumber(s:sub(2), 16) end
  local panel = vim.api.nvim_get_hl(0, { name = 'KanbanFloat', link = false })
  assert(panel.bg == color(c.bg_dark), 'Board panel does not use theme background')
  local function hl(win, name)
    local ns = vim.api.nvim_get_hl_ns({ winid = win })
    assert(ns > 0, 'Board window lacks isolated theme highlights')
    return vim.api.nvim_get_hl(ns, { name = name, link = false })
  end
  local board_win = vim.fn.bufwinid(k.items.kwindow.buf_nr)
  assert(hl(board_win, 'FloatBorder').fg == color(c.comment), 'Outer board border is still unthemed')
  local colors = { c.blue, c.cyan, c.orange, c.magenta, c.red, c.green }
  for i, list in ipairs(k.items.lists) do
    assert(hl(list.win_id, 'ListTitle').fg == color(colors[i]), 'Wrong status color for ' .. list.title)
    assert(hl(list.win_id, 'NormalFloat').bg == color(c.bg_dark), 'Column background is not themed')
  end
  local completed = k.items.lists[6].tasks[1]
  assert(hl(completed.win_id, 'Normal').fg == color(c.fg_dark), 'Completed card is not subdued')
  local first = k.items.lists[1].tasks[1]
  local second = k.items.lists[1].tasks[2]
  assert(hl(first.win_id, 'Normal').fg == color(c.fg), 'Card body is not readable theme foreground')
  assert(hl(first.win_id, 'NormalFloat').bg == color(c.bg_highlight), 'Focused card is not distinguished')
  assert(hl(second.win_id, 'NormalFloat').bg == color(c.bg), 'Inactive card background is incorrect')
  vim.api.nvim_set_current_win(second.win_id)
  assert(hl(second.win_id, 'NormalFloat').bg == color(c.bg_highlight), 'Focus highlight did not follow navigation')
  assert(hl(first.win_id, 'NormalFloat').bg == color(c.bg), 'Previous card remained focused')
  local marks = vim.api.nvim_buf_get_extmarks(first.buf_nr, vim.api.nvim_get_namespaces()['kanban-card-decoration'], 0, -1, { details = true })
  assert(#marks > 0, 'Card title has no themed decoration')
  vim.cmd.colorscheme('tokyonight')
  assert(hl(second.win_id, 'NormalFloat').bg == color(c.bg_highlight), 'Theme reload lost card styling')
  assert(vim.deep_equal(vim.fn.readfile(path), original), 'Styling changed real board content')
  vim.cmd('KanbanDiscard')
  assert(vim.api.nvim_get_hl(0, { name = 'Normal', link = false }).bg == nil, 'Styling removed editor transparency')
  print('PASS: Tokyo Night Moon panels, six status accents, isolated card text, focus tracking, title decoration, theme reload, transparency and unchanged board')
end)
if not ok then io.stderr:write(tostring(err) .. '\n'); vim.cmd('cquit 1') end
vim.cmd('qa!')
