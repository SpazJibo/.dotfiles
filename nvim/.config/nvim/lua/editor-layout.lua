-- Soft wrapping and a small, toggleable margin without changing buffer text.
local M = {}
local padding = 4

local function margin()
  return math.min(padding, math.floor((vim.o.columns - 1) / 2))
end

function M.enable()
  if vim.bo.buftype ~= '' or vim.api.nvim_win_get_config(0).relative ~= '' then return end
  local zen = require('snacks').zen
  if zen.win and zen.win:valid() then return end
  M.parent = vim.api.nvim_get_current_win()
  zen({
    toggles = {}, -- Keep diagnostics, signs, and other editor features as configured.
    center = false,
    show = { statusline = true, tabline = true },
    win = {
      width = function() return math.max(1, vim.o.columns - 2 * margin()) end,
      col = margin,
      backdrop = { transparent = false, blend = 0 },
      wo = { wrap = true, linebreak = true, breakindent = true },
    },
  })
end

function M.toggle()
  local zen = require('snacks').zen
  if zen.win and zen.win:valid() then
    zen()
  else
    M.enable()
  end
end

-- The padded view floats over its parent window, so quitting it alone would show
-- the same buffer again. Turn it into the parent's replacement, then let the
-- pending quit (with its !, write and confirm behavior) apply to it.
local function merge_before_quit()
  local zen = require('snacks').zen
  local view = zen.win
  local win = vim.api.nvim_get_current_win()
  if not (view and view:valid() and view.win == win) then return end
  local parent = M.parent
  if not (parent and vim.api.nvim_win_is_valid(parent)) then return end
  -- Detach Snacks first so it cannot float or close this window again.
  vim.api.nvim_del_augroup_by_id(view.augroup)
  if view.backdrop then view.backdrop:close() end
  zen.win = nil
  vim.api.nvim_win_set_config(win, { split = 'left', win = parent })
  vim.api.nvim_win_close(parent, false)
  -- Only reached with Neovim still open if the quit was cancelled or failed.
  -- SafeState also fires inside a confirm dialog, so wait for Normal mode.
  vim.api.nvim_create_autocmd('SafeState', {
    callback = function()
      if vim.api.nvim_get_mode().mode ~= 'n' then return end
      if vim.api.nvim_get_current_win() == win then M.enable() end
      return true -- Remove this one-time restore hook.
    end,
  })
end

local function enable_single_window()
  local windows = vim.tbl_filter(function(win)
    return vim.api.nvim_win_get_config(win).relative == ''
  end, vim.api.nvim_tabpage_list_wins(0))
  -- Respect layouts intentionally opened with splits, such as nvim -O file1 file2.
  if #windows == 1 then M.enable() end
end

function M.setup()
  vim.opt.wrap = true
  vim.opt.linebreak = true
  vim.opt.breakindent = true
  vim.api.nvim_create_user_command('TogglePadding', M.toggle, {
    force = true,
    desc = 'Toggle four-column left/right editing margins',
  })
  local group = vim.api.nvim_create_augroup('editor-layout', { clear = true })
  vim.api.nvim_create_autocmd('VimEnter', {
    group = group,
    callback = function() vim.schedule(enable_single_window) end,
  })
  vim.api.nvim_create_autocmd('QuitPre', { group = group, callback = merge_before_quit })
  if vim.v.vim_did_enter == 1 then enable_single_window() end
end

M.setup()
return M
