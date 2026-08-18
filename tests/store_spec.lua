local store = require("vdiff.store")

test("save then load round-trips a comment", function()
  local dir = vdiff_test_init_repo()
  store.append(dir .. "/.git", "src/lib.rs", 12, 14, "line one\nline two", nil)
  local loaded = store.load(dir .. "/.git")
  assert_eq(#loaded, 1, "one comment saved")
  assert_eq(loaded[1].id, "c1")
  assert_eq(loaded[1].path, "src/lib.rs")
  assert_eq(loaded[1].start_line, 12)
  assert_eq(loaded[1].end_line, 14)
  assert_eq(loaded[1].text, "line one\nline two")
  assert_eq(loaded[1].node, nil)
  assert(loaded[1].created_at:match("^%d%d%d%d%-%d%d%-%d%dT%d%d:%d%d:%d%dZ$"), "created_at is ISO-8601 UTC")
end)

test("id allocation continues past highest existing numeric suffix", function()
  local dir = vdiff_test_init_repo()
  local git_dir = dir .. "/.git"
  store.save(git_dir, {
    { id = "c3", path = "a.rs", start_line = 1, end_line = 1, text = "x", created_at = "2026-01-01T00:00:00Z" },
    { id = "c1", path = "a.rs", start_line = 2, end_line = 2, text = "y", created_at = "2026-01-01T00:00:00Z" },
  })
  local saved = store.append(git_dir, "b.rs", 5, 5, "new", nil)
  assert_eq(saved.id, "c4")
end)

test("node omitted entirely from JSON when absent", function()
  local dir = vdiff_test_init_repo()
  local git_dir = dir .. "/.git"
  store.append(git_dir, "a.rs", 1, 1, "no node here", nil)
  local raw = io.open(store.comments_path(git_dir), "r"):read("*a")
  assert(not raw:match('"node"'), "node key should not appear: " .. raw)
end)

test("node included when present", function()
  local dir = vdiff_test_init_repo()
  local git_dir = dir .. "/.git"
  store.append(git_dir, "a.rs", 1, 1, "has a node", "rust:crate")
  local loaded = store.load(git_dir)
  assert_eq(loaded[1].node, "rust:crate")
end)

test("comments sorted by path then start_line", function()
  local dir = vdiff_test_init_repo()
  local git_dir = dir .. "/.git"
  store.append(git_dir, "b.rs", 10, 10, "b10", nil)
  store.append(git_dir, "a.rs", 5, 5, "a5", nil)
  store.append(git_dir, "a.rs", 1, 1, "a1", nil)
  local loaded = store.load(git_dir)
  local order = {}
  for _, c in ipairs(loaded) do
    table.insert(order, c.path .. ":" .. c.start_line)
  end
  assert_eq(order, { "a.rs:1", "a.rs:5", "b.rs:10" })
end)

test("pretty-printed with 2-space indent", function()
  local dir = vdiff_test_init_repo()
  local git_dir = dir .. "/.git"
  store.append(git_dir, "a.rs", 1, 1, "hi", nil)
  local raw = io.open(store.comments_path(git_dir), "r"):read("*a")
  assert(raw:match('\n  {\n'), "expected 2-space indented object start, got: " .. raw)
  assert(raw:match('\n    "id"'), "expected 4-space indented field, got: " .. raw)
end)
