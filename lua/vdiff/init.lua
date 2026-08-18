-- Public entry point: `require('vdiff')`. Works with zero `setup()` call
-- (the user's config is plain Lua, no plugin-manager convention assumed);
-- `setup(opts)` is optional and only needed to opt out of defaults.

local git = require("vdiff.git")
local store = require("vdiff.store")
local marks = require("vdiff.marks")
local compose = require("vdiff.compose")

local M = {}

M._config = {
  default_mappings = true,
}

--- Optional. `opts.default_mappings = false` skips the default
--- `<leader>vc` visual-mode mapping (same effect as setting
--- `vim.g.vdiff_no_default_mappings = 1` before the plugin loads).
function M.setup(opts)
  M._config = vim.tbl_deep_extend("force", M._config, opts or {})
end

--- Resolve `bufnr` (current buffer if omitted) to `(git_dir, toplevel,
--- repo_relative_path)`, or `nil` plus a human-readable reason if this
--- buffer should be refused: unnamed, a non-file buffer (buftype ~= ""),
--- vdiff's own `vdiff-base://` diff scratch buffers, or a file outside
--- any git repo.
local function resolve_buffer(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  local name = vim.api.nvim_buf_get_name(bufnr)
  if name == "" then
    return nil, nil, nil, "vdiff: no file to comment on (unnamed buffer)"
  end
  if vim.startswith(name, "vdiff-base://") then
    return nil, nil, nil, "vdiff: can't comment on a diff scratch buffer"
  end
  if vim.bo[bufnr].buftype ~= "" then
    return nil, nil, nil, "vdiff: no file to comment on"
  end
  local abs = vim.fn.fnamemodify(name, ":p")
  local dir = vim.fn.fnamemodify(abs, ":h")
  local git_dir = git.git_dir(dir)
  local toplevel = git.toplevel(dir)
  if not git_dir or not toplevel then
    return nil, nil, nil, "vdiff: file is outside any git repository"
  end
  local rel = git.relativize(abs, toplevel)
  if not rel then
    return nil, nil, nil, "vdiff: file is outside any git repository"
  end
  return git_dir, toplevel, rel
end
M._resolve_buffer = resolve_buffer

--- Notify the vdiff host (if embedded) that a comment for `path` was
--- saved, so it can refresh whatever UI cares -- wrapped in pcall, and a
--- no-op entirely when `vim.g.vdiff_host_channel` isn't set (standalone
--- nvim), so this never errors just because the host channel is gone or
--- absent.
local function notify_host(path)
  local channel = vim.g.vdiff_host_channel
  if not channel then
    return
  end
  pcall(vim.rpcnotify, channel, "vdiff_comment_saved", { path = path })
end

--- Save one comment for `bufnr`'s file over `start_line..end_line`
--- (1-based inclusive) with body `text` and optional `node`, then refresh
--- that buffer's marks and notify the host. The one place every compose
--- flow's submit callback funnels through.
local function save_comment(bufnr, start_line, end_line, text, node)
  local git_dir, _, rel, reason = resolve_buffer(bufnr)
  if not git_dir then
    vim.notify(reason, vim.log.levels.WARN)
    return
  end
  store.append(git_dir, rel, start_line, end_line, text, node)
  marks.refresh_buffer(bufnr)
  notify_host(rel)
end

--- Host API: open the compose float for `start_line..end_line` (1-based
--- inclusive) in the current buffer, saving the result with `opts.node`
--- (if given) attached. This is what vdiff's Rust side (or any other
--- caller, e.g. a keymap) drives programmatically -- the same flow
--- `:VdiffComment` uses internally.
function M.comment_range(start_line, end_line, opts)
  opts = opts or {}
  local bufnr = vim.api.nvim_get_current_buf()
  local _, _, rel, reason = resolve_buffer(bufnr)
  if not rel then
    vim.notify(reason, vim.log.levels.WARN)
    return
  end
  local range_label = start_line == end_line and tostring(start_line) or (start_line .. "-" .. end_line)
  local title = rel .. ":" .. range_label
  compose.open(title, function(text)
    save_comment(bufnr, start_line, end_line, text, opts.node)
  end)
end

--- `:VdiffComment` implementation: resolves the range from `range = true`
--- opts (`line1`/`line2` -- defaults to the current line with no visual
--- selection) and opens the compose float with no `node`.
function M.comment_command(opts)
  M.comment_range(opts.line1, opts.line2, {})
end

--- `:VdiffComments` implementation: load every comment for the current
--- buffer's repo into the quickfix list and open it. Refuses gracefully
--- (notify, no error) for the same buffer classes `:VdiffComment` refuses.
function M.list_comments()
  local git_dir, _, _, reason = resolve_buffer()
  if not git_dir then
    vim.notify(reason, vim.log.levels.WARN)
    return
  end
  local ok, comments = pcall(store.load, git_dir)
  if not ok then
    vim.notify("vdiff: failed to load comments.json", vim.log.levels.ERROR)
    return
  end
  if #comments == 0 then
    vim.notify("vdiff: no comments in this repo", vim.log.levels.INFO)
    return
  end
  local toplevel = git.toplevel(vim.fn.getcwd())
  local qf = {}
  for _, c in ipairs(comments) do
    local filename = c.path
    if toplevel then
      filename = toplevel .. "/" .. c.path
    end
    local first_line = (c.text or ""):match("^[^\n]*") or ""
    table.insert(qf, {
      filename = filename,
      lnum = c.start_line,
      text = first_line,
    })
  end
  vim.fn.setqflist({}, " ", { title = "vdiff comments", items = qf })
  vim.cmd("copen")
end

--- Re-render marks for the current buffer -- called from
--- BufReadPost/BufWinEnter autocmds (`plugin/vdiff.lua`) and after every
--- comment save.
function M.refresh_marks(bufnr)
  marks.refresh_buffer(bufnr)
end

return M
