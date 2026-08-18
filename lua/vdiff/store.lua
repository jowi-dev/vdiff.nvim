-- Pure-ish data model + IO for the comment store: `<git-dir>/vdiff/comments.json`.
-- Mirrors vdiff (the Rust host)'s `review::comments`/`review::store` module
-- pair exactly -- this file IS the contract's implementation on the nvim
-- side, so vdiff's Rust `serde_json::from_str::<Vec<Comment>>` reads
-- whatever this writes without any translation layer.

local git = require("vdiff.git")

local M = {}

--- Full path to the comment store for the repo whose git-dir is `git_dir`.
function M.comments_path(git_dir)
  return git_dir .. "/vdiff/comments.json"
end

--- Load every stored comment for `git_dir`'s repo, or `{}` if the store
--- doesn't exist yet (a fresh repo with nothing captured is not an
--- error). Raises (via `error`) on a store that exists but isn't valid
--- JSON -- a corrupt store is worth surfacing loudly rather than silently
--- discarding whatever's in it.
function M.load(git_dir)
  local path = M.comments_path(git_dir)
  local stat = vim.uv.fs_stat(path)
  if not stat then
    return {}
  end
  local fd = assert(io.open(path, "r"))
  local contents = fd:read("*a")
  fd:close()
  if contents == nil or contents == "" then
    return {}
  end
  return vim.json.decode(contents)
end

--- Sort `comments` in place by `(path, start_line)` -- the stable ordering
--- the on-disk JSON is always written in, matching vdiff's Rust
--- `sort_comments` exactly so `comments.json` stays human-diffable
--- regardless of which side (nvim plugin or vdiff itself, if it ever
--- writes directly) last touched it.
function M.sort(comments)
  table.sort(comments, function(a, b)
    if a.path ~= b.path then
      return a.path < b.path
    end
    return a.start_line < b.start_line
  end)
end

--- Save `comments` (assumed already [`M.sort`]-ordered) as pretty-printed
--- (2-space indent) JSON, creating `<git_dir>/vdiff/` if needed.
--- `vim.json.encode` has no pretty-print option, so this hand-indents via
--- a small recursive encoder instead of shelling out to `jq` or pulling in
--- a dependency for one formatting need.
function M.save(git_dir, comments)
  local dir = git_dir .. "/vdiff"
  vim.fn.mkdir(dir, "p")
  local path = M.comments_path(git_dir)
  local fd = assert(io.open(path, "w"))
  fd:write(M._encode_pretty(comments))
  fd:close()
end

--- The next id to assign: `"c<n>"` where `n` is one more than the highest
--- numeric suffix already in use among ids of the form `c<digits>` (`0` if
--- none match). Mirrors vdiff's Rust `next_id` exactly, including
--- tolerating hand-edited non-numeric ids by ignoring them.
function M.next_id(existing)
  local max = 0
  for _, c in ipairs(existing) do
    local digits = c.id and c.id:match("^c(%d+)$")
    if digits then
      local n = tonumber(digits)
      if n and n > max then
        max = n
      end
    end
  end
  return "c" .. (max + 1)
end

--- ISO-8601 UTC timestamp with second precision, e.g.
--- `"2026-08-18T10:05:30Z"`.
function M.now_iso8601()
  return os.date("!%Y-%m-%dT%H:%M:%SZ")
end

--- Append `comment` to `comments` and re-sort -- the one mutating entry
--- point every caller should use, mirroring vdiff's Rust `add_comment`.
function M.add(comments, comment)
  table.insert(comments, comment)
  M.sort(comments)
  return comments
end

--- Build a full comment record from `path, start_line, end_line, text` and
--- optional `node`, allocating its id against `existing` and stamping
--- `created_at` now. `node` omitted entirely (not `nil`-valued) when
--- absent, matching vdiff's Rust `#[serde(skip_serializing_if =
--- "Option::is_none")]`.
function M.build_comment(existing, path, start_line, end_line, text, node)
  local comment = {
    id = M.next_id(existing),
    path = path,
    start_line = start_line,
    end_line = end_line,
    text = text,
    created_at = M.now_iso8601(),
  }
  if node ~= nil then
    comment.node = node
  end
  return comment
end

--- Append one comment to the store at `git_dir`, allocating its id off
--- whatever's already there, and return the saved comment. This is the
--- one high-level entry point compose flows call: load, build, add, save.
function M.append(git_dir, path, start_line, end_line, text, node)
  local existing = M.load(git_dir)
  local comment = M.build_comment(existing, path, start_line, end_line, text, node)
  M.add(existing, comment)
  M.save(git_dir, existing)
  return comment
end

--- The field order each comment object is encoded in -- fixed (not
--- alphabetical) so the shape reads the same as the contract's example
--- every time; JSON key order carries no semantic meaning and vdiff's
--- serde reads by name; this is purely for human-diffability.
local FIELD_ORDER = { "id", "path", "start_line", "end_line", "text", "node", "created_at" }

local function encode_string(s)
  return vim.json.encode(s)
end

--- Hand-rolled pretty printer, 2-space indent, for exactly the shape this
--- store writes: a JSON array of flat comment objects (string/number
--- fields only, `node` optional). Not a general-purpose JSON pretty
--- printer -- deliberately narrow, since that's all this module ever
--- serializes and a general one (arbitrary nesting, unicode escaping
--- edge cases, ...) is more machinery than the contract needs.
function M._encode_pretty(comments)
  if #comments == 0 then
    return "[]"
  end
  local parts = { "[\n" }
  for i, c in ipairs(comments) do
    table.insert(parts, "  {\n")
    local fields = {}
    for _, key in ipairs(FIELD_ORDER) do
      local value = c[key]
      if value ~= nil then
        local encoded
        if key == "start_line" or key == "end_line" then
          encoded = tostring(math.floor(value))
        else
          encoded = encode_string(tostring(value))
        end
        table.insert(fields, string.format('    "%s": %s', key, encoded))
      end
    end
    table.insert(parts, table.concat(fields, ",\n"))
    table.insert(parts, "\n  }")
    if i < #comments then
      table.insert(parts, ",")
    end
    table.insert(parts, "\n")
  end
  table.insert(parts, "]")
  return table.concat(parts)
end

return M
