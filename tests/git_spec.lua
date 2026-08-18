local git = require("vdiff.git")
local store = require("vdiff.store")

test("git_dir resolves the repo's .git directory", function()
  local dir = vdiff_test_init_repo()
  local resolved = git.git_dir(dir)
  assert_eq(resolved, dir .. "/.git")
end)

test("toplevel resolves the repo's working-tree root", function()
  local dir = vdiff_test_init_repo()
  vim.fn.mkdir(dir .. "/sub", "p")
  local resolved = git.toplevel(dir .. "/sub")
  assert_eq(resolved, dir)
end)

test("relativize strips the toplevel prefix and keeps forward slashes", function()
  local dir = vdiff_test_init_repo()
  local rel = git.relativize(dir .. "/src/lib.rs", dir)
  assert_eq(rel, "src/lib.rs")
end)

test("relativize returns nil for a path outside toplevel", function()
  local dir = vdiff_test_init_repo()
  local rel = git.relativize("/somewhere/else/lib.rs", dir)
  assert_eq(rel, nil)
end)

test("linked worktree resolves its own git-dir under the main repo", function()
  local dir = vdiff_test_init_repo()
  local worktree = vim.fn.tempname() -- a path that doesn't exist yet -- `git worktree add` creates it.
  vdiff_test_run({ "git", "-C", dir, "worktree", "add", "-b", "review-branch", worktree })
  local resolved_worktree = vim.uv.fs_realpath(worktree)

  local wt_git_dir = git.git_dir(resolved_worktree)
  -- The linked worktree's git-dir is NOT `<worktree>/.git` (that's a
  -- gitlink *file*, not a directory) -- it's the main repo's
  -- `.git/worktrees/<name>` directory. This is exactly the case
  -- `--absolute-git-dir` exists to get right.
  assert(wt_git_dir ~= resolved_worktree .. "/.git", "worktree git-dir must not be <worktree>/.git")
  assert(wt_git_dir:match("^" .. vim.pesc(dir) .. "/%.git/worktrees/"), "expected under main repo's .git/worktrees/, got: " .. tostring(wt_git_dir))

  -- And the comment store lives under that resolved git-dir, independent
  -- of the main worktree's own store.
  store.append(git.git_dir(dir), "shared.rs", 1, 1, "main worktree comment", nil)
  store.append(wt_git_dir, "shared.rs", 2, 2, "linked worktree comment", nil)

  local main_comments = store.load(git.git_dir(dir))
  local wt_comments = store.load(wt_git_dir)
  assert_eq(#main_comments, 1)
  assert_eq(#wt_comments, 1)
  assert_eq(main_comments[1].text, "main worktree comment")
  assert_eq(wt_comments[1].text, "linked worktree comment")
end)
