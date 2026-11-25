-- Tokyo Night colors scoped to Kanban floats, not the transparent editor.
local M = {}
local k, colors
local decoration = vim.api.nvim_create_namespace('kanban-card-decoration')

local function accent(list, index)
  local title = list.title:lower()
  if title:find('blocked', 1, true) then return colors.red end
  if title:find('review', 1, true) or title:find('waiting', 1, true) then return colors.magenta end
  if title:find('progress', 1, true) or title:find('doing', 1, true) then return colors.orange end
  if title:find('done', 1, true) or title:find('complete', 1, true) then return colors.green end
  if title:find('next', 1, true) then return colors.cyan end
  local fallback = { colors.blue, colors.cyan, colors.orange, colors.magenta, colors.red, colors.green }
  return fallback[(index - 1) % #fallback + 1]
end

local function namespace(name, bg, fg, border, heading)
  local ns = vim.api.nvim_create_namespace('kanban-theme-' .. name)
  for _, group in ipairs({ 'Normal', 'NormalNC', 'NormalFloat' }) do
    vim.api.nvim_set_hl(ns, group, { fg = fg, bg = bg })
  end
  vim.api.nvim_set_hl(ns, 'FloatBorder', { fg = border, bg = bg })
  vim.api.nvim_set_hl(ns, 'ListTitle', { fg = heading, bold = true })
  vim.api.nvim_set_hl(ns, 'KanbanCardHeading', { fg = heading, bold = true })
  vim.api.nvim_set_hl(ns, 'KanbanCardLink', { fg = colors.cyan, underline = true })
  vim.api.nvim_set_hl(ns, 'TaskCompleted', { fg = colors.fg_dark })
  return ns
end

local function style_task(task, lane, index)
  if not task.win_id or not vim.api.nvim_win_is_valid(task.win_id) then return end
  local focused = vim.api.nvim_get_current_win() == task.win_id
  local color = accent(lane, index)
  local bg = focused and colors.bg_highlight or colors.bg
  local fg = task.check and colors.fg_dark or colors.fg
  local ns = namespace('card-' .. index .. '-' .. tostring(task.check) .. '-' .. tostring(focused),
    bg, fg, focused and color or colors.comment, task.check and colors.green or color)
  vim.api.nvim_win_set_hl_ns(task.win_id, ns)
  vim.api.nvim_buf_clear_namespace(task.buf_nr, decoration, 0, -1)
  local lines = vim.api.nvim_buf_get_lines(task.buf_nr, 0, -1, false)
  local title = lines[1] or ''
  local last = title:find('**', 3, true) -- Rook's bold ID/title, without tinting its long description.
  local title_end = last and last + 1 or #title
  if title_end > 0 then
    vim.api.nvim_buf_set_extmark(task.buf_nr, decoration, 0, 0, {
      end_col = title_end, hl_group = 'KanbanCardHeading', priority = 200,
    })
  end
  for row, line in ipairs(lines) do
    for start, finish in line:gmatch('()%[%[.-%]%]()') do
      vim.api.nvim_buf_set_extmark(task.buf_nr, decoration, row - 1, start - 1, {
        end_col = finish - 1, hl_group = 'KanbanCardLink', priority = 210,
      })
    end
  end
end

function M.refresh()
  if not k or not k.active or not k.items then return end
  local panel = k.items.kwindow and k.items.kwindow.buf_nr
  if panel then
    for _, win in ipairs(vim.api.nvim_list_wins()) do
      if vim.api.nvim_win_get_buf(win) == panel then
        vim.api.nvim_win_set_hl_ns(win,
          namespace('panel', colors.bg_dark, colors.fg, colors.comment, colors.magenta))
      end
    end
  end
  for i, list in ipairs(k.items.lists or {}) do
    if list.win_id and vim.api.nvim_win_is_valid(list.win_id) then
      vim.api.nvim_win_set_hl_ns(list.win_id,
        namespace('lane-' .. i, colors.bg_dark, colors.fg, accent(list, i), accent(list, i)))
    end
    for _, task in ipairs(list.tasks or {}) do style_task(task, list, i) end
  end
end

function M.apply()
  colors = require('tokyonight.colors').setup()
  local highlights = {
    KanbanFloat = { fg = colors.fg, bg = colors.bg_dark },
    ListFloat = { fg = colors.fg, bg = colors.bg_dark },
    ListTitle = { fg = colors.blue, bold = true },
    KanbanTitle = { fg = colors.magenta, bold = true },
    TaskFloat = { fg = colors.fg, bg = colors.bg },
    TaskFloatCompleted = { fg = colors.green, bg = colors.bg },
    TaskTitle = { fg = colors.blue, bold = true },
    TaskCompleted = { fg = colors.fg_dark },
    TaskDue = { fg = colors.cyan },
    TaskDueToday = { fg = colors.orange, bold = true },
    TaskDueDead = { fg = colors.red, bold = true },
    TaskDueSoon = { fg = colors.orange },
    TaskTag = { fg = colors.magenta },
  }
  for name, opts in pairs(highlights) do vim.api.nvim_set_hl(0, name, opts) end
  M.refresh()
end

function M.setup(board)
  k = board
  if M.installed then M.apply(); return end
  M.installed = true
  local list_highlight, task_highlight = k.fn.lists.highlight, k.fn.tasks.highlight
  k.fn.lists.highlight = function(...)
    list_highlight(...)
    M.refresh()
  end
  k.fn.tasks.highlight = function(...)
    task_highlight(...)
    M.refresh()
  end
  local group = vim.api.nvim_create_augroup('kanban-tokyonight', { clear = true })
  vim.api.nvim_create_autocmd('WinEnter', { group = group, callback = M.refresh })
  vim.api.nvim_create_autocmd('ColorScheme', { group = group, callback = M.apply })
  M.apply()
end
return M
