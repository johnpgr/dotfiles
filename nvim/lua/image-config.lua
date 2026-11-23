vim.pack.add({ "https://github.com/3rd/image.nvim" })

if vim.fn.executable("magick") == 0 then
    vim.notify("image.nvim needs the ImageMagick CLI (magick) to decode images", vim.log.levels.WARN)
    return
end

local image_file_patterns = { "*.png", "*.jpg", "*.jpeg", "*.gif", "*.webp", "*.avif", "*.bmp", "*.heic" }

-- image.nvim hijacks image buffers and draws markdown images from BufWinEnter,
-- which fires after BufReadPre and FileType, so setting it up from those events
-- still covers the buffer that triggered the load.
local load_group = vim.api.nvim_create_augroup("ImageLoad", { clear = true })

local function load_image_plugin()
    vim.api.nvim_clear_autocmds({ group = load_group })

    local image = require("image")
    image.setup({
        backend = "kitty",
        -- The CLI processor avoids building the magick LuaRock against LuaJIT.
        processor = "magick_cli",
        integrations = {
            markdown = {
                enabled = true,
                filetypes = { "markdown" },
                clear_in_insert_mode = false,
                download_remote_images = true,
                only_render_image_at_cursor = false,
            },
            neorg = { enabled = false },
            typst = { enabled = false },
            html = { enabled = false },
            css = { enabled = false },
        },
        max_height_window_percentage = 50,
        window_overlap_clear_enabled = true,
        -- ui2 keeps its cmdline float (ft "cmd") open at full editor width, so
        -- unless its windows are ignored every window counts as overlapped and no
        -- image is ever drawn.
        window_overlap_clear_ft_ignore = {
            "cmd",
            "msg",
            "pager",
            "dialog",
            "blink-cmp-menu",
            "blink-cmp-documentation",
            "",
        },
        editor_only_render_when_focused = true,
        tmux_show_only_in_active_window = true,
        -- Opening one of these renders the image instead of its raw bytes.
        hijack_file_patterns = image_file_patterns,
    })

    vim.keymap.set("n", "<leader>ti", function()
        if image.is_enabled() then
            image.disable()
        else
            image.enable()
        end
    end, { desc = "Toggle inline images" })
end

vim.api.nvim_create_autocmd("FileType", {
    group = load_group,
    pattern = "markdown",
    callback = load_image_plugin,
})
vim.api.nvim_create_autocmd("BufReadPre", {
    group = load_group,
    pattern = image_file_patterns,
    callback = load_image_plugin,
})
