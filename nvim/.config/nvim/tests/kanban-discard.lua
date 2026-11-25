-- nvim --headless -u ~/.config/nvim/init.lua -l ~/.config/nvim/tests/kanban-discard.lua
local root = vim.fn.resolve(vim.fn.expand('~/.hermes/cache/scratch/kanban-discard-') .. vim.fn.getpid())
local ok, err = pcall(function()
  vim.o.columns, vim.o.lines = 180, 55
  vim.fn.mkdir(root, 'p')
  local source = vim.fn.expand('~/Documents/SpazVault/boards/rook-a-cyber-tale.md')
  local original = vim.fn.readfile(source)
  local board = root .. '/Rook.md'
  local note = root .. '/note.md'
  vim.fn.writefile(original, board)
  vim.fn.writefile({ '# plain note' }, note)
  local k = require('kanban')
  local function kd() vim.api.nvim_feedkeys(vim.keycode('<Space>kd'), 'mx', false) end
  local function open_board()
    vim.cmd.edit(vim.fn.fnameescape(board))
    assert(vim.wait(5000, function() return k.active and vim.bo.filetype == 'kanban' end, 20), 'Board did not open')
  end
  local function no_floats()
    for _, w in ipairs(vim.api.nvim_list_wins()) do
      assert(vim.api.nvim_win_get_config(w).relative == '', 'A board window is still open')
    end
  end
  local function settled()
    vim.wait(200, function() return false end)
    assert(not k.active, 'Board still active (or reopened) after Space-kd')
    no_floats()
    assert(vim.deep_equal(vim.fn.readfile(board), original), 'Discard wrote to the board')
    assert(vim.fn.bufloaded(board) == 0, 'Hidden board source was left loaded (would block auto-reopen)')
  end

  -- 1. Nothing else open: falls back to Oil in the board's folder.
  open_board()
  kd(); settled()
  assert(vim.bo.filetype == 'oil', 'Expected Oil, got ' .. vim.bo.filetype)
  assert(vim.fn.resolve((require('oil').get_current_dir():gsub('/$', ''))) == root, 'Oil opened the wrong folder')
  local oil_buf = vim.api.nvim_get_current_buf()

  -- 2. Opened from Oil: returns to that Oil buffer.
  open_board()
  kd(); settled()
  assert(vim.api.nvim_get_current_buf() == oil_buf, 'Did not return to the Oil buffer it came from')

  -- 3. Opened from a note, with an unsaved board edit: returns to the note, edit discarded.
  vim.cmd.edit(vim.fn.fnameescape(note))
  local note_buf = vim.api.nvim_get_current_buf()
  open_board()
  vim.api.nvim_set_current_win(k.items.lists[1].tasks[1].win_id)
  vim.cmd('KanbanTaskToggleComplete')
  kd(); settled()
  assert(vim.api.nvim_get_current_buf() == note_buf, 'Did not return to the previous note')

  -- 4. No board open: harmless no-op.
  kd()
  assert(vim.api.nvim_get_current_buf() == note_buf and not k.active, 'Space-kd without a board changed state')

  assert(vim.deep_equal(vim.fn.readfile(source), original), 'Real board was modified during tests')
  print('PASS: Space-kd discards without writing; returns to previous note, to originating Oil, or opens Oil when nothing else is open; no-op without a board; real board untouched')
end)
vim.fn.delete(root, 'rf')
if not ok then io.stderr:write(tostring(err) .. '\n'); vim.cmd('cquit 1') end
vim.cmd('qa!')
