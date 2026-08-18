-- The compose UX: a floating scratch window for writing a (possibly
-- multi-line) comment body, shared by `:VdiffComment` and the host API
-- (`require('vdiff').comment_range`) alike.

local M = {}

local FOOTER = "  <CR>/:w save   q/<Esc> cancel  "

--- Open a floating markdown-filetype scratch window titled `title` and
--- call `on_submit(text)` with the buffer's joined-with-newlines contents
--- once the user submits (`<CR>` in normal mode, or `:w`). Calls neither
--- callback (just closes) on cancel (`q`/`<Esc>` in normal mode) or on an
--- empty/whitespace-only body -- an accidental empty submit silently
--- becomes a cancel rather than saving a blank comment.
function M.open(title, on_submit)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].buftype = "acwrite"
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].filetype = "markdown"
  vim.bo[buf].swapfile = false

  local width = math.min(80, math.floor(vim.o.columns * 0.6))
  local height = math.min(15, math.floor(vim.o.lines * 0.4))
  width = math.max(width, 30)
  height = math.max(height, 5)

  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = math.floor((vim.o.lines - height) / 2),
    col = math.floor((vim.o.columns - width) / 2),
    style = "minimal",
    border = "rounded",
    title = " " .. title .. " ",
    title_pos = "center",
  })
  pcall(function()
    vim.wo[win].winbar = FOOTER
  end)

  local closed = false
  local function close()
    if closed then
      return
    end
    closed = true
    if vim.api.nvim_win_is_valid(win) then
      vim.api.nvim_win_close(win, true)
    end
  end

  local function submit()
    local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
    local text = table.concat(lines, "\n")
    close()
    if text:match("%S") == nil then
      return -- empty/whitespace-only: silent cancel, no comment saved.
    end
    on_submit(text)
  end

  local function cancel()
    close()
  end

  vim.api.nvim_create_autocmd("BufWriteCmd", {
    buffer = buf,
    callback = function()
      vim.bo[buf].modified = false
      submit()
    end,
  })

  local opts = { buffer = buf, nowait = true, silent = true }
  vim.keymap.set("n", "<CR>", submit, opts)
  vim.keymap.set("n", "q", cancel, opts)
  vim.keymap.set("n", "<Esc>", cancel, opts)

  vim.cmd("startinsert")
  return buf, win
end

return M
