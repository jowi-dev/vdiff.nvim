-- Extmark rendering for captured comments: a highlighted range plus a
-- gutter sign over every commented line range in a buffer, refreshed
-- whenever the buffer's file (re)loads or a new comment is saved for it.

local git = require("vdiff.git")
local store = require("vdiff.store")

local M = {}

local NS = vim.api.nvim_create_namespace("vdiff-comments")

--- Highlight groups, `default = true` so a user's own colorscheme (loaded
--- after this plugin, e.g. via `colorscheme` in their config) can override
--- them without a `vim.api.nvim_set_hl` fight -- `default` highlights only
--- take effect if nothing else has already defined that group.
local function define_highlights()
  vim.api.nvim_set_hl(0, "VdiffComment", { bg = "#33265c", default = true })
  vim.api.nvim_set_hl(0, "VdiffCommentSign", { fg = "#9d7cd8", default = true })
end

--- Render every comment anchored to `path` (repo-relative) into `bufnr`'s
--- extmarks, having first cleared the namespace so stale marks (from a
--- comment later hand-deleted out of `comments.json`) never linger.
--- `comments` is the full, already-loaded list for the repo; this filters
--- it down to `path` itself.
function M.render(bufnr, path, comments)
  define_highlights()
  vim.api.nvim_buf_clear_namespace(bufnr, NS, 0, -1)
  for _, c in ipairs(comments) do
    if c.path == path then
      local start_row = c.start_line - 1
      local end_row = c.end_line -- exclusive, so inclusive end_line - 1 + 1
      pcall(vim.api.nvim_buf_set_extmark, bufnr, NS, start_row, 0, {
        end_row = end_row,
        end_col = 0,
        hl_eol = true,
        hl_group = "VdiffComment",
        sign_text = "▐",
        sign_hl_group = "VdiffCommentSign",
      })
    end
  end
end

--- Re-render marks for `bufnr`, resolving its git-dir/repo-relative path
--- itself and loading the current on-disk store fresh -- the one entry
--- point autocmds and the post-save refresh both call. A no-op (not an
--- error) for any buffer refuse_reason would also reject: unnamed,
--- non-file, `vdiff-base://` scratch, or outside a git repo.
function M.refresh_buffer(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  local name = vim.api.nvim_buf_get_name(bufnr)
  if name == "" or vim.bo[bufnr].buftype ~= "" then
    return
  end
  if vim.startswith(name, "vdiff-base://") then
    return
  end
  local dir = vim.fn.fnamemodify(name, ":h")
  local git_dir = git.git_dir(dir)
  local toplevel = git.toplevel(dir)
  if not git_dir or not toplevel then
    return
  end
  local rel = git.relativize(vim.fn.fnamemodify(name, ":p"), toplevel)
  if not rel then
    return
  end
  local ok, comments = pcall(store.load, git_dir)
  if not ok then
    return
  end
  M.render(bufnr, rel, comments)
end

return M
