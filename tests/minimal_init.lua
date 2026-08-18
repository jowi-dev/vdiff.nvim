-- Minimal init for the headless test harness: put the plugin (and this
-- repo checkout itself, so `tests/` scripts can require sibling helpers)
-- on the runtimepath, nothing else. No plugin manager, no user config --
-- `nvim --headless -u tests/minimal_init.lua -l tests/run.lua` should work
-- from a bare `nvim` install with no other setup.

local this_file = debug.getinfo(1, "S").source:sub(2) -- strip the leading "@"
local root = vim.fn.fnamemodify(this_file, ":p:h:h")
vim.opt.runtimepath:append(root)
vim.opt.swapfile = false
