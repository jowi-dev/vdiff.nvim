-- Hand-rolled test harness (no plenary dependency, per the plugin's own
-- constraint on runtime deps): each `test(name, fn)` call runs immediately,
-- catching errors via pcall; failures are collected and printed at the
-- end, then the process exits nonzero if anything failed. `assert_eq`
-- gives a readable diff-ish message via `vim.inspect` rather than Lua's
-- bare `assert(a == b)`.

local failures = {}
local pass_count = 0

local function assert_eq(actual, expected, msg)
  if not vim.deep_equal(actual, expected) then
    error(
      string.format(
        "%s\n  expected: %s\n  actual:   %s",
        msg or "values differ",
        vim.inspect(expected),
        vim.inspect(actual)
      ),
      2
    )
  end
end
_G.assert_eq = assert_eq

local function test(name, fn)
  local ok, err = pcall(fn)
  if ok then
    pass_count = pass_count + 1
    io.write("ok   " .. name .. "\n")
  else
    table.insert(failures, { name = name, err = err })
    io.write("FAIL " .. name .. "\n")
  end
end
_G.test = test

-- Temp dir helpers -----------------------------------------------------

local function run(cmd)
  local result = vim.system(cmd, { text = true }):wait()
  if result.code ~= 0 then
    error("command failed: " .. table.concat(cmd, " ") .. "\n" .. (result.stderr or ""))
  end
  return result.stdout
end
_G.vdiff_test_run = run

local function mktemp_dir()
  local base = vim.fn.tempname()
  vim.fn.mkdir(base, "p")
  return base
end

--- Build a fresh git repo in a new temp dir, with one commit so
--- `rev-parse` etc. have something to work against. Returns the repo's
--- working-tree root (absolute, symlink-resolved -- macOS's /tmp is a
--- symlink to /private/tmp, and git itself resolves to the real path, so
--- tests comparing against `git.toplevel()`'s output need to compare like
--- for like).
local function init_repo()
  local dir = mktemp_dir()
  run({ "git", "-C", dir, "init", "-q", "-b", "main" })
  run({ "git", "-C", dir, "config", "user.email", "test@example.com" })
  run({ "git", "-C", dir, "config", "user.name", "Test" })
  vim.fn.writefile({ "hello" }, dir .. "/README.md")
  run({ "git", "-C", dir, "add", "README.md" })
  run({ "git", "-C", dir, "commit", "-q", "-m", "init" })
  local resolved = vim.uv.fs_realpath(dir)
  return resolved or dir
end
_G.vdiff_test_init_repo = init_repo

-- Run the suites --------------------------------------------------------
-- (`tests/` isn't under a `lua/` dir, so it's not on the default
-- `require()` package.path -- add it explicitly rather than nesting specs
-- under `lua/tests/`, which would ship test code inside the installed
-- plugin's module tree.)

local this_file = debug.getinfo(1, "S").source:sub(2) -- strip the leading "@"
local this_dir = vim.fn.fnamemodify(this_file, ":p:h")
package.path = this_dir .. "/?.lua;" .. package.path

require("store_spec")
require("git_spec")

io.write("\n" .. pass_count .. " passed, " .. #failures .. " failed\n")
if #failures > 0 then
  for _, f in ipairs(failures) do
    io.write("\n--- " .. f.name .. " ---\n" .. tostring(f.err) .. "\n")
  end
  os.exit(1)
end
os.exit(0)
