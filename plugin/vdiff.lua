-- Command/autocmd/mapping registration -- loaded automatically by nvim's
-- runtime path scan (this is `plugin/`, not `lua/`), including inside
-- vdiff's embedded nvim session, which runs the user's normal config and
-- therefore this plugin too, with zero extra wiring on vdiff's Rust side.

if vim.g.loaded_vdiff then
  return
end
vim.g.loaded_vdiff = true

local vdiff = require("vdiff")

vim.api.nvim_create_user_command("VdiffComment", function(opts)
  vdiff.comment_command(opts)
end, { range = true, bar = true })

vim.api.nvim_create_user_command("VdiffComments", function()
  vdiff.list_comments()
end, { bar = true })

vim.api.nvim_create_augroup("vdiff_comments", { clear = true })

vim.api.nvim_create_autocmd({ "BufReadPost", "BufWinEnter" }, {
  group = "vdiff_comments",
  callback = function(args)
    vdiff.refresh_marks(args.buf)
  end,
})

vim.keymap.set("x", "<Plug>(vdiff-comment)", ":VdiffComment<CR>", { silent = true })

if not vim.g.vdiff_no_default_mappings then
  vim.keymap.set("x", "<leader>vc", "<Plug>(vdiff-comment)", { silent = true })
end
