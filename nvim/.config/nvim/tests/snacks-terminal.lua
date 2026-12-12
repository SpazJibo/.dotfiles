-- Run with the real config: nvim --headless '+luafile ~/.config/nvim/tests/snacks-terminal.lua'
local ok, err = xpcall(function()
  local terminal = Snacks.image.terminal
  local old_term, old_program = vim.env.TERM, vim.env.TERM_PROGRAM
  local function check(term, program, detected, expected)
    vim.env.TERM, vim.env.TERM_PROGRAM = term, program
    terminal._env = nil
    terminal._terminal = { terminal = detected }
    local env = terminal.env()
    assert(env.name == expected.name, vim.inspect(env))
    assert(not not env.supported == not not expected.supported, vim.inspect(env))
    assert(not not env.placeholders == not not expected.placeholders, vim.inspect(env))
    assert(not not env.remote == not not expected.remote, vim.inspect(env))
  end
  -- Avoid inherited transport/multiplexer overrides in these isolated cases.
  for _, name in ipairs({'TMUX', 'ZELLIJ', 'SSH_CLIENT', 'SSH_CONNECTION'}) do vim.env[name] = nil end
  check('xterm-rex', 'rex', 'unknown', {name='rex', supported=true, placeholders=true, remote=true})
  check('xterm-256color', 'ghostty', 'ghostty', {name='ghostty', supported=true, placeholders=true})
  check('xterm-256color', nil, 'unknown', {name=''})
  vim.env.TERM, vim.env.TERM_PROGRAM = old_term, old_program
  print('Snacks terminal regression: Rex byte transfer, Ghostty, unsupported terminal OK')
end, debug.traceback)
if not ok then
  vim.api.nvim_err_writeln(err)
  vim.cmd('cquit 1')
end
vim.cmd('qa!')
