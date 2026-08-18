-- Git plumbing: resolve the git-dir and repo-relative path for a file,
-- the two facts the comment store's location and contract depend on.
--
-- Deliberately shells out to `git rev-parse` rather than hand-parsing
-- `.git` (which can be a file, not a directory, under `git worktree add`
-- or submodules) or walking parents looking for `.git` ourselves --
-- `--absolute-git-dir` already does exactly that resolution correctly,
-- including the linked-worktree case where the real git-dir lives under
-- the main repo's `.git/worktrees/<name>`.

local M = {}

--- Run `git -C dir <args>`, returning the first output line (trimmed) or
--- nil on any failure (not a git repo, git not on PATH, non-zero exit).
--- Synchronous (`vim.system(...):wait()`) -- these calls are on the
--- critical path of a user hitting `<CR>` to submit a comment, and a
--- fire-and-forget async round trip would just add a callback layer for
--- no benefit at this size.
local function git_line(dir, args)
  local cmd = vim.list_extend({ "git", "-C", dir }, args)
  local ok, result = pcall(function()
    return vim.system(cmd, { text = true }):wait()
  end)
  if not ok or result.code ~= 0 then
    return nil
  end
  local out = result.stdout or ""
  local line = out:match("^[^\n]*")
  if line == nil or line == "" then
    return nil
  end
  return line
end

--- The absolute git directory for the repo containing `dir` (a directory
--- path, e.g. a file's `:h`), or nil if `dir` isn't inside a git repo at
--- all. This is what `<git-dir>/vdiff/comments.json` is joined onto --
--- NOT `<toplevel>/.git` by hand, so linked worktrees (each with their own
--- git-dir under the main repo's `.git/worktrees/<name>`) get their own
--- independent comment store per the data contract.
function M.git_dir(dir)
  return git_line(dir, { "rev-parse", "--absolute-git-dir" })
end

--- The repo's working-tree root (absolute path) for the repo containing
--- `dir`, or nil if `dir` isn't inside a git repo.
function M.toplevel(dir)
  return git_line(dir, { "rev-parse", "--show-toplevel" })
end

--- `path` (absolute) made relative to `toplevel` (absolute, no trailing
--- slash -- `git rev-parse --show-toplevel`'s own convention), with
--- forward slashes per the data contract. Returns nil if `path` isn't
--- actually under `toplevel`.
function M.relativize(path, toplevel)
  local prefix = toplevel
  if not vim.endswith(prefix, "/") then
    prefix = prefix .. "/"
  end
  if not vim.startswith(path, prefix) then
    return nil
  end
  return path:sub(#prefix + 1)
end

return M
