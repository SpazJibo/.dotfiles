-- A read-only, wrapped card reader; never creates a task-description note.
local M = {}
local k, popup
local ns = vim.api.nvim_create_namespace('kanban-preview-theme')
local marks = vim.api.nvim_create_namespace('kanban-preview-decoration')

local function geometry()
  local width = math.max(1, math.min(120, math.floor(vim.o.columns * 0.85), vim.o.columns - 4))
  local height = math.max(1, math.min(math.floor(vim.o.lines * 0.75), vim.o.lines - vim.o.cmdheight - 4))
  return {
    relative = 'editor', width = width, height = height,
    row = math.max(0, math.floor((vim.o.lines - vim.o.cmdheight - height - 2) / 2)),
    col = math.max(0, math.floor((vim.o.columns - width - 2) / 2)),
  }
end

function M.close()
  local old = popup
  popup = nil
  if not old then return end
  if vim.api.nvim_win_is_valid(old.win) then vim.api.nvim_win_close(old.win, true) end
  if vim.api.nvim_win_is_valid(old.origin) then vim.api.nvim_set_current_win(old.origin) end
end

local function style()
  if not popup or not vim.api.nvim_win_is_valid(popup.win) then return end
  local c = require('tokyonight.colors').setup()
  local accent = c.blue
  if vim.api.nvim_win_is_valid(popup.origin) then
    local source_ns = vim.api.nvim_get_hl_ns({ winid = popup.origin })
    if source_ns >= 0 then
      accent = vim.api.nvim_get_hl(source_ns, { name = 'KanbanCardHeading', link = false }).fg or accent
    end
  end
  for _, name in ipairs({ 'Normal', 'NormalNC', 'NormalFloat' }) do
    vim.api.nvim_set_hl(ns, name, { fg = c.fg, bg = c.bg })
  end
  vim.api.nvim_set_hl(ns, 'FloatBorder', { fg = accent, bg = c.bg })
  vim.api.nvim_set_hl(ns, 'FloatTitle', { fg = accent, bg = c.bg, bold = true })
  vim.api.nvim_set_hl(ns, 'FloatFooter', { fg = c.fg_dark, bg = c.bg })
  vim.api.nvim_set_hl(ns, 'KanbanPreviewHeading', { fg = accent, bold = true })
  vim.api.nvim_set_hl(ns, 'KanbanPreviewLink', { fg = c.cyan, underline = true })
  vim.api.nvim_win_set_hl_ns(popup.win, ns)
  vim.api.nvim_buf_clear_namespace(popup.buf, marks, 0, -1)
  local lines = vim.api.nvim_buf_get_lines(popup.buf, 0, -1, false)
  local first = lines[1] or ''
  local ending = first:find('**', 3, true)
  if #first > 0 then
    vim.api.nvim_buf_set_extmark(popup.buf, marks, 0, 0, {
      end_col = ending and ending + 1 or #first, hl_group = 'KanbanPreviewHeading', priority = 200,
    })
  end
  for row, line in ipairs(lines) do
    for start, finish in line:gmatch('()%[%[.-%]%]()') do
      vim.api.nvim_buf_set_extmark(popup.buf, marks, row - 1, start - 1, {
        end_col = finish - 1, hl_group = 'KanbanPreviewLink', priority = 210,
      })
    end
  end
end

function M.open()
  if popup then M.close(); return end
  if not k or not k.active then
    vim.notify('Focus a Kanban card before opening its preview', vim.log.levels.INFO)
    return
  end
  local found, focus = pcall(k.fn.tasks.utils.get_focus, k)
  if not found then
    vim.notify('Focus a Kanban card before opening its preview', vim.log.levels.INFO)
    return
  end
  local lane = k.items.lists[focus.list_num]
  local task = lane.tasks[focus.task_num]
  local origin = task.win_id
  local lines = vim.api.nvim_buf_get_lines(task.buf_nr, 0, -1, false)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = 'wipe'
  vim.bo[buf].swapfile = false
  vim.bo[buf].undofile = false
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  vim.bo[buf].readonly = true
  local conf = vim.tbl_extend('force', geometry(), {
    style = 'minimal', border = 'rounded', zindex = 70,
    title = ' Card · ' .. lane.title .. ' ', title_pos = 'center',
    footer = ' Esc / q close · j / k scroll ', footer_pos = 'center',
  })
  local win = vim.api.nvim_open_win(buf, true, conf)
  popup = { win = win, buf = buf, origin = origin }
  vim.wo[win].wrap = true
  vim.wo[win].linebreak = true
  vim.wo[win].breakindent = true
  vim.wo[win].scrolloff = 2
  vim.wo[win].conceallevel = 0
  vim.wo[win].spell = false
  vim.wo[win].cursorline = false
  for _, key in ipairs({ '<Esc>', 'q', '<leader>kp' }) do
    vim.keymap.set('n', key, M.close, { buffer = buf, silent = true, desc = 'Close card preview' })
  end
  for key, motion in pairs({ j = 'gj', k = 'gk' }) do
    vim.keymap.set('n', key, motion, { buffer = buf, silent = true })
  end
  style()
end

local function map_card(buf)
  vim.keymap.set('n', '<leader>kp', M.open, { buffer = buf, silent = true, desc = 'Preview full Kanban card' })
end

function M.setup(board)
  k = board
  if not M.installed then
    M.installed = true
    local keymap = k.keymap
    k.keymap = function(buf) keymap(buf); map_card(buf) end
  end
  for _, lane in ipairs(k.items and k.items.lists or {}) do
    for _, task in ipairs(lane.tasks) do
      if task.buf_nr and vim.api.nvim_buf_is_valid(task.buf_nr) then map_card(task.buf_nr) end
    end
  end
  vim.api.nvim_create_user_command('KanbanPreview', M.open, { force = true, desc = 'Read full card in a large popup' })
  local group = vim.api.nvim_create_augroup('kanban-card-preview', { clear = true })
  vim.api.nvim_create_autocmd('VimResized', {
    group = group, callback = function()
      if popup and vim.api.nvim_win_is_valid(popup.win) then vim.api.nvim_win_set_config(popup.win, geometry()) end
    end,
  })
  vim.api.nvim_create_autocmd('ColorScheme', { group = group, callback = style })
  vim.api.nvim_create_autocmd('WinClosed', {
    group = group, callback = function(ev)
      local old = popup
      if not old then return end
      if ev.match == tostring(old.win) then
        popup = nil
        vim.schedule(function()
          if vim.api.nvim_win_is_valid(old.origin) then vim.api.nvim_set_current_win(old.origin) end
        end)
      elseif ev.match == tostring(old.origin) then
        vim.schedule(function() if popup == old then M.close() end end)
      end
    end,
  })
end
return M
