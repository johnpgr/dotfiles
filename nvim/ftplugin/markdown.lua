-- wrap is window-local; opt_local scopes it to this buffer, so other buffers
-- opened later in the same window keep the global nowrap.
vim.opt_local.wrap = true
vim.opt_local.linebreak = true
