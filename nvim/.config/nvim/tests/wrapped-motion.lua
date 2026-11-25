-- Run: nvim --headless -u NONE -l nvim/.config/nvim/tests/wrapped-motion.lua
local root = vim.fn.fnamemodify(debug.getinfo(1, 'S').source:sub(2), ':p:h:h')
local keymaps = root .. '/lua/keymaps.lua'
dofile(keymaps)
vim.o.columns = 40
vim.o.lines = 20
vim.wo.wrap = true
vim.wo.number = false
vim.wo.relativenumber = false
vim.wo.signcolumn = 'no'
vim.wo.foldcolumn = '0'
vim.api.nvim_buf_set_lines(0, 0, -1, false, {'header', string.rep('x', 160), 'middle', 'tail'})
local function keys(text)
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(text, true, false, true), 'xt', false)
end
local function cursor() return vim.api.nvim_win_get_cursor(0) end
vim.api.nvim_win_set_cursor(0, {2, 90})
keys('k')
local up = cursor()
assert(up[1] == 2 and up[2] < 90, 'k must move up one wrapped row: ' .. vim.inspect(up))
keys('j')
assert(vim.deep_equal(cursor(), {2, 90}), 'j must return down one wrapped row')
vim.api.nvim_win_set_cursor(0, {4, 0})
keys('2k')
assert(cursor()[1] == 2, '2k must retain buffer-line movement')
keys('2j')
assert(cursor()[1] == 4, '2j must retain buffer-line movement')
vim.api.nvim_win_set_cursor(0, {2, 90})
keys('vk')
local visual_up = cursor()
assert(visual_up[1] == 2 and visual_up[2] < 90, 'Visual k must move through wrapped rows')
keys('<Esc>')
assert(vim.fn.maparg('k', 'o') == '', 'Operator-pending k must not be remapped')
dofile(keymaps)
vim.api.nvim_win_set_cursor(0, {2, 90})
keys('k')
assert(cursor()[1] == 2 and cursor()[2] < 90, 'Reload must retain the mapping')
for _, motion in ipairs({{'<Up>', '<Down>'}, {'k', 'j'}}) do
  vim.api.nvim_win_set_cursor(0, {2, 90})
  keys(motion[1])
  assert(vim.deep_equal(cursor(), up), motion[1] .. ' must move up one wrapped row')
  keys(motion[2])
  assert(vim.deep_equal(cursor(), {2, 90}), motion[2] .. ' must move down one wrapped row')
  vim.api.nvim_win_set_cursor(0, {4, 0})
  keys('2' .. motion[1])
  assert(cursor()[1] == 2, 'Counted up must retain buffer-line movement')
  keys('2' .. motion[2])
  assert(cursor()[1] == 4, 'Counted down must retain buffer-line movement')
  vim.api.nvim_win_set_cursor(0, {2, 90})
  keys('v' .. motion[1])
  assert(vim.deep_equal(cursor(), up), 'Visual up must move one wrapped row')
  keys(motion[2])
  assert(vim.deep_equal(cursor(), {2, 90}), 'Visual down must move one wrapped row')
  keys('<Esc>')
end
vim.api.nvim_win_set_cursor(0, {2, 90})
keys('i<Up><Cmd>lua vim.g.wrapped_insert_up = vim.api.nvim_win_get_cursor(0)<CR><Down><Esc>')
assert(vim.deep_equal(vim.g.wrapped_insert_up, up), 'Insert Up must move up one wrapped row')
vim.g.wrapped_insert_up = nil
assert(vim.deep_equal(cursor(), {2, 89}), 'Insert arrows must return to the same wrapped-row position')
assert(vim.fn.maparg('<Up>', 'o') == '', 'Operator-pending Up must not be remapped')
assert(vim.fn.maparg('<Down>', 'o') == '', 'Operator-pending Down must not be remapped')
assert(vim.api.nvim_buf_get_lines(0, 1, 2, false)[1] == string.rep('x', 160), 'Navigation must not edit text')
print('PASS: wrapped j/k and arrows, counts, visual/insert modes, operator mappings, and reload')
vim.cmd('qa!')
