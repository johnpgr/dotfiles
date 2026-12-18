local ui2 = require("vim._core.ui2")
local cmd = vim.api.nvim_create_user_command
local autocmd = vim.api.nvim_create_autocmd
local map = vim.keymap.set

local function has_executable(name)
	return vim.fn.executable(name) == 1
end

vim.g.icons_enabled = true
vim.g.loaded_netrw = 1
vim.g.loaded_netrwPlugin = 1
vim.g.loaded_nvim_dir_plugin = 1
vim.g.mapleader = " "

vim.o.number = true
vim.o.cursorline = true
vim.o.cursorlineopt = "number"
vim.o.confirm = true
vim.o.termguicolors = true
vim.o.splitright = true
vim.o.splitbelow = true
vim.o.winborder = "single"
vim.o.autocomplete = false
vim.o.signcolumn = "yes"
vim.o.foldcolumn = "0"
vim.o.numberwidth = 1
vim.o.syntax = "off"
vim.o.exrc = true
vim.o.secure = true
vim.o.undofile = true
vim.o.swapfile = false
vim.o.updatetime = 200
vim.o.autoindent = true
vim.o.smartindent = true
vim.o.smartcase = true
vim.o.ignorecase = true
vim.o.expandtab = true
vim.o.shiftwidth = 4
vim.o.tabstop = 4
vim.o.wrap = false

vim.opt.diffopt:append("linematch:60")
require("statusline")

-- tsconfig files legitimately contain comments and trailing commas, and jsonls
-- only parses them without errors when the filetype is jsonc.
vim.filetype.add({
	filename = {
		["tsconfig.json"] = "jsonc",
		["jsconfig.json"] = "jsonc",
	},
	pattern = {
		[".*/[tj]sconfig%..*%.json"] = "jsonc",
	},
})

-- Neovim's jsonc syntax flags trailing commas as errors, but tsconfig files may
-- legally contain them, so clear that group in tsconfig buffers.
autocmd("FileType", {
	pattern = "jsonc",
	callback = function()
		local bufnr = vim.api.nvim_get_current_buf()
		if not vim.api.nvim_buf_get_name(bufnr):match("[tj]sconfig[^/]*%.json$") then
			return
		end

		-- The runtime loads the syntax file from a FileType handler of its own,
		-- so clear after those have run.
		vim.schedule(function()
			if vim.api.nvim_buf_is_valid(bufnr) then
				vim.api.nvim_buf_call(bufnr, function()
					vim.cmd("silent! syntax clear jsonTrailingCommaError")
				end)
			end
		end)
	end,
})

if #vim.api.nvim_list_uis() > 0 then
	ui2.enable()
else
	autocmd("UIEnter", {
		once = true,
		callback = function()
			ui2.enable()
		end,
	})
end

if vim.g.clipboard == nil then
	local is_windows_or_wsl = vim.fn.has("win32") == 1 or vim.env.WSL_DISTRO_NAME ~= nil
	if is_windows_or_wsl and (has_executable("win32yank.exe") or has_executable("win32yank")) then
		vim.g.clipboard = "win32yank"
	end
end
vim.opt.clipboard = "unnamedplus"

vim.pack.add({
    "https://github.com/xiyaowong/transparent.nvim",
    "https://github.com/travisvroman/adwaita.nvim",
    "https://github.com/sainnhe/everforest",
    "https://github.com/Mofiqul/vscode.nvim",
    "https://github.com/vague-theme/vague.nvim",
    "https://github.com/sainnhe/sonokai",
    "https://github.com/chomosuke/typst-preview.nvim",
    "https://github.com/lewis6991/gitsigns.nvim",
    "https://github.com/luukvbaal/statuscol.nvim",
    "https://github.com/tpope/vim-abolish",
    "https://github.com/lukas-reineke/indent-blankline.nvim",
    "https://github.com/farmergreg/vim-lastplace",
    "https://github.com/folke/which-key.nvim",
    "https://github.com/johmsalas/text-case.nvim",
    "https://github.com/Axlefublr/selabel.nvim",
    "https://github.com/ChmaraX/herdr-nvim",
    "https://github.com/stevearc/quicker.nvim",
    "https://github.com/sindrets/diffview.nvim",
    "https://github.com/windwp/nvim-ts-autotag",
    "https://github.com/SmiteshP/nvim-navic",
    "https://github.com/utilyre/barbecue.nvim",
    "https://github.com/morhetz/gruvbox",
    'https://github.com/MeanderingProgrammer/render-markdown.nvim',
})

require("mini")

-- LSP hover and signature floats are nofile markdown buffers. A float already
-- frames its contents, so the language heading and the code background only
-- add a band around a one-line signature.
require("render-markdown").setup({
	overrides = {
		buftype = {
			nofile = {
				code = { language = false, disable_background = true },
			},
		},
	},
})

require("transparent").setup({
    exclude_groups = { "StatusLine", "StatusLineNC", "WinBar", "WinBarNC", "barbecue_normal" },
    extra_groups = { "NormalFloat", "FloatBorder", "FloatTitle", "FloatFooter", "Pmenu" },
})

require("nvim-ts-autotag").setup({
	aliases = {
		crystal = "html",
		ecr = "html",
	},
})

require("ibl").setup({
    enabled = false,
	indent = { char = "│", tab_char = "│" },
	scope = { enabled = false },
})

require("treesitter-config")
require("blink-cmp")

vim.lsp.enable("rust_analyzer")
vim.lsp.enable("clangd")
vim.lsp.enable("clojure_lsp")
vim.lsp.enable("jsonls")

require("diffview").setup({
	use_icons = vim.g.icons_enabled,
	view = {
		merge_tool = {
			layout = "diff3_mixed",
			disable_diagnostics = true,
			winbar_info = true,
		},
	},
})

map("n", "<leader>gD", ":DiffviewOpen ", { desc = "Git DiffView" })
map("n", "<leader>gh", function()
	vim.cmd("DiffviewFileHistory " .. vim.fn.expand("%"))
end, { desc = "Git file history (Current)" })
map("n", "<leader>gH", "<cmd>DiffviewFileHistory<cr>", { desc = "Git file history (All)" })
require("diffview-pr")
map("n", "<leader>gp", "<cmd>DiffviewPR<cr>", { desc = "Review GitHub PR" })
require("agent-session-diff")

require("herdr-nvim").setup({})
require("herdr-hc")

-- The plugin wraps the comments in a fixed header (with repository and branch)
-- and a closing instruction, and offers no option to omit them.
require("herdr-nvim.prompt").format = function(items)
	local lines = {}
	for index, item in ipairs(items) do
		local comment = item.comment
		table.insert(lines, string.format("%d. %s:%d-%d", index, comment.file, comment.start_line, comment.end_line))
		for snippet_index = 1, math.min(3, #(item.snippet or {})) do
			table.insert(lines, "   > " .. item.snippet[snippet_index])
		end
		table.insert(lines, "   Comment: " .. comment.text)
		table.insert(lines, "")
	end
	return vim.trim(table.concat(lines, "\n"))
end

-- Extend herdr-nvim's comments to Diffview: the new-side pane is the real file
-- buffer, so the comment lands on the file rather than the diff view.
local diffview_comments = require("diffview-comments")
local herdr = require("herdr-nvim")

local function comment_line()
	if diffview_comments.in_diffview() then
		diffview_comments.comment_line()
		return
	end
	herdr.comment_line()
end

local function comment_selection()
	if diffview_comments.in_diffview() then
		diffview_comments.comment_selection()
		return
	end
	herdr.comment_selection()
end

map("n", "<leader>ac", comment_line, { desc = "Comment line" })
map("x", "<leader>ac", comment_selection, { desc = "Comment selection" })

require("textcase").setup()
require("selabel-config").setup({})
require("quicker").setup({
	keys = {
		{
			">",
			function()
				require("quicker").expand({ before = 2, after = 2, add_to_existing = true })
			end,
			desc = "Expand quickfix context",
		},
		{
			"<",
			function()
				require("quicker").collapse()
			end,
			desc = "Collapse quickfix context",
		},
	},
})

local function pick_case()
	vim.ui.select({
		{ label = "camelCase", key = "c", method = "to_camel_case" },
		{ label = "PascalCase", key = "p", method = "to_pascal_case" },
		{ label = "snake_case", key = "s", method = "to_snake_case" },
		{ label = "dash-case", key = "d", method = "to_dash_case" },
		{ label = "CONSTANT_CASE", key = "n", method = "to_constant_case" },
		{ label = "UPPER CASE", key = "u", method = "to_upper_case" },
		{ label = "lower case", key = "l", method = "to_lower_case" },
		{ label = "Title Case", key = "t", method = "to_title_case" },
		{ label = "dot.case", key = ".", method = "to_dot_case" },
		{ label = "Title-Dash Case", key = "T", method = "to_title_dash_case" },
		{ label = "Phrase case", key = "P", method = "to_phrase_case" },
	}, {
		prompt = "Text case",
		format_item = function(item)
			return item.label
		end,
	}, function(choice)
		if choice then
			require("textcase").quick_replace(choice.method)
		end
	end)
end

map({ "n", "x" }, "tc", pick_case, { desc = "Text case conversion" })

require("which-key").setup({
	preset = "helix",
	icons = vim.g.icons_enabled and { mappings = true } or {
		breadcrumb = "",
		separator = "->",
		group = "",
		ellipsis = "...",
		mappings = false,
		rules = false,
		colors = false,
		keys = {
			Up = "Up ",
			Down = "Down ",
			Left = "Left ",
			Right = "Right ",
			C = "C-",
			M = "M-",
			D = "D-",
			S = "S-",
			CR = "CR ",
			Esc = "Esc ",
			ScrollWheelDown = "ScrollWD ",
			ScrollWheelUp = "ScrollWU ",
			NL = "NL ",
			BS = "BS ",
			Space = "SPC ",
			Tab = "Tab ",
			F1 = "F1",
			F2 = "F2",
			F3 = "F3",
			F4 = "F4",
			F5 = "F5",
			F6 = "F6",
			F7 = "F7",
			F8 = "F8",
			F9 = "F9",
			F10 = "F10",
			F11 = "F11",
			F12 = "F12",
		},
	},
	win = {
		border = "single",
		height = { min = 4, max = math.huge },
	},
})

require("gitsigns").setup({
	attach_to_untracked = true,
    current_line_blame = true,
	preview_config = {
		border = "single",
		focusable = false,
	},
})

local statuscol_builtin = require("statuscol.builtin")
require("statuscol").setup({
	-- nvim-tree draws its own rows and shows diagnostics inline, so the
	-- shared sign/line-number column would only add empty cells there.
	ft_ignore = { "NvimTree" },
	segments = {
		{
			sign = { namespace = { "gitsigns", "diagnostic%.signs" }, maxwidth = 1, colwidth = 1, wrap = true },
			click = "v:lua.ScSa",
		},
		{
			-- Keep the padding space unconditional: statuscol's not_empty test
			-- reads win_col_off, which ignores its own sign cell, so the space
			-- vanished as soon as a hunk appeared and the text jumped a cell.
			text = { statuscol_builtin.lnumfunc, " " },
			click = "v:lua.ScLa",
		},
	},
})

local function nav_hunk(direction)
	if vim.wo.diff then
		local key = direction == "next" and "]c" or "[c"
		vim.cmd.normal({ key, bang = true })
		return
	end

	local popup = require("gitsigns.popup")
	popup.close("hunk")

	local win = vim.api.nvim_get_current_win()
	if vim.api.nvim_win_get_config(win).relative ~= "" then
		for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
			if vim.api.nvim_win_get_config(w).relative == "" then
				vim.api.nvim_set_current_win(w)
				break
			end
		end
	end

	local gitsigns = require("gitsigns")
	local bufnr = vim.api.nvim_get_current_buf()
	local hunks = gitsigns.get_hunks(bufnr) or {}
	if #hunks == 0 then
		return
	end

	local cur = vim.api.nvim_win_get_cursor(0)[1]
	local target

	if direction == "next" then
		for _, h in ipairs(hunks) do
			if h.added.start > cur then
				target = h.added.start
				break
			end
		end
		if not target then
			target = hunks[1].added.start
		end
	else
		for i = #hunks, 1, -1 do
			if hunks[i].added.start < cur then
				target = hunks[i].added.start
				break
			end
		end
		if not target then
			target = hunks[#hunks].added.start
		end
	end

	target = math.max(1, math.min(target, vim.api.nvim_buf_line_count(bufnr)))
	vim.api.nvim_win_set_cursor(0, { target, 0 })

	vim.schedule(function()
		gitsigns.preview_hunk()
	end)
end

map("n", "]h", function()
	nav_hunk("next")
end, { desc = "Next hunk" })
map("n", "[h", function()
	nav_hunk("prev")
end, { desc = "Previous hunk" })
map("n", "<leader>hs", "<cmd>Gitsigns stage_hunk<cr>", { desc = "Stage hunk" })
map("n", "<leader>hr", "<cmd>Gitsigns reset_hunk<cr>", { desc = "Reset hunk" })
map("n", "<leader>hu", "<cmd>Gitsigns undo_stage_hunk<cr>", { desc = "Undo stage hunk" })
map("n", "<leader>gB", "<cmd>Gitsigns blame<cr>", { desc = "Git blame" })
map("n", "<leader>gd", "<cmd>Gitsigns diffthis<cr>", { desc = "Git diff" })
map("n", "<leader>tb", "<cmd>Gitsigns toggle_current_line_blame<cr>", { desc = "Toggle blame inline" })
map("n", "<leader>hp", "<cmd>Gitsigns preview_hunk<cr>", { desc = "Preview hunk" })
map("n", "<leader>hi", "<cmd>Gitsigns preview_hunk_inline<cr>", { desc = "Preview hunk inline" })
map("n", "<leader>hd", "<cmd>Gitsigns toggle_word_diff<cr>", { desc = "Toggle word diff" })

vim.keymap.set("n", "<leader>tu", function()
	vim.cmd.packadd("nvim.undotree")
	vim.cmd.Undotree()
end, { desc = "Undotree" })

cmd("Tex", function()
	vim.cmd("new | terminal")
end, { desc = "Open a terminal in a horizontal split" })

cmd("Vtex", function()
	vim.cmd("vnew | terminal")
end, { desc = "Open a terminal in a vertical split" })

local herdr_nav = require("herdr")
map("n", "<C-h>", function()
	herdr_nav.navigate("h")
end, { desc = "Focus split left" })
map("n", "<C-j>", function()
	herdr_nav.navigate("j")
end, { desc = "Focus split down" })
map("n", "<C-k>", function()
	herdr_nav.navigate("k")
end, { desc = "Focus split up" })
map("n", "<C-l>", function()
	herdr_nav.navigate("l")
end, { desc = "Focus split right" })
map("n", "<A-h>", function()
	herdr_nav.resize("h")
end, { desc = "Resize split left" })
map("n", "<A-j>", function()
	herdr_nav.resize("j")
end, { desc = "Resize split down" })
map("n", "<A-k>", function()
	herdr_nav.resize("k")
end, { desc = "Resize split up" })
map("n", "<A-l>", function()
	herdr_nav.resize("l")
end, { desc = "Resize split right" })

map("n", "<C-p>", "<C-w>p", { desc = "Focus previous window" })
map("n", "<leader>q", "<cmd>quit<cr>", { desc = "Quit" })
map("n", "<leader>co", "<cmd>copen<cr>", { desc = "Open quickfix list" })
map("n", "<leader>cc", "<cmd>cclose<cr>", { desc = "Close quickfix list" })
map("n", "<leader>,", function()
	local buffers = {}
	for _, info in ipairs(vim.fn.getbufinfo({ buflisted = 1 })) do
		local name = info.name ~= "" and vim.fn.fnamemodify(info.name, ":~:.") or "[No Name]"
		table.insert(buffers, { bufnr = info.bufnr, name = name, lastused = info.lastused })
	end

	if #buffers == 0 then
		vim.notify("No listed buffers", vim.log.levels.INFO)
		return
	end

	table.sort(buffers, function(a, b)
		return a.lastused > b.lastused
	end)

	vim.ui.select(buffers, {
		prompt = "Open buffers",
		format_item = function(buffer)
			return buffer.name
		end,
	}, function(buffer)
		if buffer then
			vim.api.nvim_cmd({ cmd = "buffer", args = { tostring(buffer.bufnr) } }, {})
		end
	end)
end, { desc = "Switch listed buffer" })
map("n", "]t", "<cmd>tabnext<cr>", { desc = "Tab next" })
map("n", "[t", "<cmd>tabprev<cr>", { desc = "Tab prev" })
map("n", "<Esc>", function()
	vim.api.nvim_buf_clear_namespace(0, vim.api.nvim_create_namespace("nvim.multicursor"), 0, -1)
	vim.cmd.nohlsearch()
end, { desc = "Clear multicursors and highlights" })
map("n", "<leader>re", "<cmd>restart<cr>", { desc = "Restart" })
map("t", "<Esc><Esc>", "<C-\\><C-n>", { desc = "Exit terminal mode" })
map("n", "yig", ":%y<CR>", { desc = "Yank buffer" })
map("n", "vig", "ggVG", { desc = "Visual select buffer" })
map("n", "cig", ":%d<CR>i", { desc = "Change buffer" })
map("v", "J", ":m '>+1<CR>gv=gv", { desc = "Move line down" })
map("v", "K", ":m '<-2<CR>gv=gv", { desc = "Move line up" })
map("v", "<", "<gv", { desc = "Decrease indent" })
map("v", ">", ">gv", { desc = "Increase indent" })

map("n", "<leader>m", "<cmd>Compile<cr>", { desc = "Compile something" })

for name, split_command in pairs({
	Explore = "edit",
	Sexplore = "split",
	Vexplore = "vsplit",
}) do
	cmd(name, function(opts)
		vim.api.nvim_cmd({ cmd = split_command, args = { opts.args ~= "" and opts.args or "." } }, {})
	end, { nargs = "?", complete = "dir", desc = "Open a directory with Oil" })
end

autocmd("TextYankPost", {
	group = vim.api.nvim_create_augroup("YankHighlight", { clear = true }),
	pattern = "*",
	callback = function()
		vim.hl.hl_op()
	end,
})

require("compile")
require("fff-nvim")
require("neogit-config")
require("oil-config")
require("rooter")
-- require("nvim-tree-config")
require("typst-preview").setup({})
require("image-config")

require("vague").setup({
    transparent = true,
    bold = false,
    italic = false
})

-- [LSPs]
vim.diagnostic.config({
    virtual_text = { source = "if_many" },
    severity_sort = true,
    signs = {
        text = {
            [vim.diagnostic.severity.ERROR] = "■",
            [vim.diagnostic.severity.WARN] = "■",
            [vim.diagnostic.severity.INFO] = "■",
            [vim.diagnostic.severity.HINT] = "■",
        },
    },
})

require("lsp-keymaps")
vim.lsp.semantic_tokens.enable(false)

vim.lsp.config("lattice", {
  cmd = { "lattice" },
  filetypes = { "crystal" },
  root_markers = { "shard.yml", ".git" },
})

vim.lsp.config("ameba_ls", {
  cmd = { "ameba-ls" },
  filetypes = { "crystal" },
  root_markers = { "shard.yml", ".ameba.yml", ".git" },
})

-- vim.lsp.config("tsgo", {
--   cmd = { "tsc", "--lsp", "--stdio" },
--   filetypes = { "javascript", "javascriptreact", "typescript", "typescriptreact" },
--   root_markers = { "tsconfig.json", "jsconfig.json", "package.json", ".git" },
-- })

vim.lsp.enable({
    "lattice",
    "ameba_ls",
    "tsgo",
})

require("barbecue").setup({
    attach_navic = false,
    show_navic = false,
    show_dirname = true,
    show_basename = true,
    exclude_filetypes = {
        "netrw", "oil", "help", "toggleterm", "neogitstatus",
        "NeogitStatus", "NeogitCommitMessage", "qf",
        "DiffviewFiles", "DiffviewFileHistory",
    },
    kinds = vim.g.icons_enabled and {} or false,
    symbols = {
        separator = vim.g.icons_enabled and "" or ">",
        ellipsis = "…",
    },
    theme = {
        normal = { bg = "NONE" },
    },
    custom_section = function(bufnr)
        if vim.bo[bufnr].modified then
            return { { vim.g.icons_enabled and " ●" or " [+]", "Comment" } }
        end
        return " "
    end,
})

vim.g.everforest_enable_italic = false
vim.g.everforest_disable_italic_comment = 1
vim.g.everforest_transparent_background = 1
vim.g.everforest_float_style = "blend"

vim.g.sonokai_style = 'shusia'
vim.g.sonokai_better_performance = 1
vim.g.sonokai_transparent_background = 1
vim.g.sonokai_float_style = "blend"
vim.g.sonokai_diagnostic_virtual_text = "colored"

vim.g.gruvbox_sign_column = 'bg0'
vim.g.gruvbox_bold = 0

vim.g.adwaita_transparent = true

autocmd("ColorScheme", {
    group = vim.api.nvim_create_augroup("WinbarBackground", { clear = true }),
    callback = function()
        for _, name in ipairs({ "WinBar", "WinBarNC" }) do
            local highlight = vim.api.nvim_get_hl(0, { name = name, link = false })
            highlight.bg = "NONE"
            highlight.ctermbg = "NONE"
            vim.api.nvim_set_hl(0, name, highlight)
        end
    end,
})

local function match_float_backgrounds()
    local normal = vim.api.nvim_get_hl(0, { name = "Normal", link = false })
    for _, name in ipairs({ "NormalFloat", "FloatBorder", "FloatTitle", "FloatFooter", "Pmenu" }) do
        local highlight = vim.api.nvim_get_hl(0, { name = name, link = false })
        highlight.bg = normal.bg
        highlight.ctermbg = normal.ctermbg
        if name == "Pmenu" then
            highlight.reverse = false
            if highlight.cterm then
                highlight.cterm.reverse = false
            end
        end
        vim.api.nvim_set_hl(0, name, highlight)
    end

    local selection = vim.api.nvim_get_hl(0, { name = "PmenuSel", link = false })
    selection.underline = false
    selection.undercurl = false
    if selection.cterm then
        selection.cterm.underline = false
        selection.cterm.undercurl = false
    end
    vim.api.nvim_set_hl(0, "PmenuSel", selection)

    local thumb = vim.api.nvim_get_hl(0, { name = "PmenuThumb", link = false })
    thumb.ctermbg = 8
    vim.api.nvim_set_hl(0, "PmenuThumb", thumb)
end

autocmd("ColorScheme", {
    group = vim.api.nvim_create_augroup("FloatBackground", { clear = true }),
    callback = match_float_backgrounds,
})
match_float_backgrounds()

-- With cursorlineopt=number only the number is marked, so a CursorLineNr
-- background would read as a stray block; keep the gutter background instead.
autocmd("ColorScheme", {
    group = vim.api.nvim_create_augroup("CursorLineNumberBackground", { clear = true }),
    callback = function()
        local line_number = vim.api.nvim_get_hl(0, { name = "LineNr", link = false })
        local highlight = vim.api.nvim_get_hl(0, { name = "CursorLineNr", link = false })
        highlight.bg = line_number.bg
        highlight.ctermbg = line_number.ctermbg
        vim.api.nvim_set_hl(0, "CursorLineNr", highlight)
    end,
})

-- Colorschemes define DiagnosticUnderline* as plain underline, and the built-in
-- defaults do the same, so run this once for the defaults and again after every
-- colorscheme load.
local function undercurl_diagnostics()
    for _, severity in ipairs({ "Error", "Warn", "Info", "Hint", "Ok" }) do
        local name = "DiagnosticUnderline" .. severity
        local highlight = vim.api.nvim_get_hl(0, { name = name, link = false })
        highlight.underline = false
        highlight.undercurl = true
        highlight.cterm = { undercurl = true }
        vim.api.nvim_set_hl(0, name, highlight)
    end
end

autocmd("ColorScheme", {
    group = vim.api.nvim_create_augroup("DiagnosticUndercurl", { clear = true }),
    callback = undercurl_diagnostics,
})
undercurl_diagnostics()

-- Colorscheme follows the terminal defaults.

-- Without termguicolors the built-in selection and diff groups use the 16-colour
-- ANSI palette: Visual is a 0/15 pair, DiffAdd and DiffText fill the line with
-- ANSI green or cyan under an ANSI 15 foreground, and DiffChange has no cterm
-- background at all. The light terminal palette maps 0 and 15 to near-black, so
-- the selection becomes a solid dark block and added lines lose their syntax
-- colours. The 256-colour cube and grey ramp (16-255) are fixed and independent
-- of the terminal theme, so a pale or deep tint with no foreground keeps syntax
-- colours legible on either background. DiffDelete keeps its red foreground for
-- the filler dashes. ColorColumn is reverse video in the same way, and
-- render-markdown draws code blocks and inline code with it.
local cterm_backgrounds = {
    ColorColumn = { light = 254, dark = 236 },
    Visual = { light = 252, dark = 238 },
    VisualNOS = { light = 252, dark = 238 },
    DiffAdd = { light = 194, dark = 22 },
    DiffChange = { light = 230, dark = 236 },
    DiffText = { light = 153, dark = 24 },
    DiffDelete = { light = 224, dark = 52 },
}

local function apply_backgrounds_without_truecolor()
    if vim.o.termguicolors then
        return
    end

    for name, backgrounds in pairs(cterm_backgrounds) do
        local highlight = vim.api.nvim_get_hl(0, { name = name, link = false })
        if name ~= "DiffDelete" then
            highlight.ctermfg = nil
            highlight.cterm = {}
        end
        highlight.ctermbg = backgrounds[vim.o.background]
        vim.api.nvim_set_hl(0, name, highlight)
    end
end

-- Neovim sets 'background' from the terminal's reply after startup, then reloads
-- the built-in highlights after OptionSet has fired, which restores the ANSI
-- colours. Deferring the reapply lets it run after that reload. OptionSet does
-- not fire during startup, so a reply that arrives before VimEnter needs that
-- event.
local background_group = vim.api.nvim_create_augroup("BackgroundsWithoutTruecolor", { clear = true })
autocmd({ "ColorScheme", "VimEnter" }, {
    group = background_group,
    callback = apply_backgrounds_without_truecolor,
})
autocmd("OptionSet", {
    group = background_group,
    pattern = { "background", "termguicolors" },
    callback = function()
        vim.schedule(apply_backgrounds_without_truecolor)
    end,
})
apply_backgrounds_without_truecolor()

-- The built-in highlight definitions give these groups only GUI colours.
-- Without termguicolors Comment and the indent-blankline guide fall back to the
-- terminal's default foreground and read as bright as the code, and CursorLine,
-- which fff uses for the selected row, draws no background at all. Use a dim
-- background and a light foreground for it: a light terminal's black default
-- foreground would otherwise vanish into the dark selection.
-- Markdown code blocks resolve to Special, and the injected language's groups
-- (@variable and the like) carry no cterm foreground to override it, so every
-- token in a hover signature took the same colour. An empty definition stops
-- the fallback to Special and leaves the injected colours alone.
local function apply_cterm_fallbacks_without_truecolor()
    if vim.o.termguicolors then
        return
    end

    for _, name in ipairs({ "Comment", "@ibl.indent.char.1" }) do
        local highlight = vim.api.nvim_get_hl(0, { name = name, link = false })
        if not highlight.ctermfg then
            vim.api.nvim_set_hl(0, name, { ctermfg = 8, update = true })
        end
    end

    vim.api.nvim_set_hl(0, "@markup.raw.block.markdown", {})

    local cursorline = vim.api.nvim_get_hl(0, { name = "CursorLine", link = false })
    if not cursorline.ctermbg then
        vim.api.nvim_set_hl(0, "CursorLine", { ctermbg = 236, ctermfg = 253, update = true })
    end
end

local cterm_fallback_group = vim.api.nvim_create_augroup("CtermFallbacks", { clear = true })
autocmd("ColorScheme", { group = cterm_fallback_group, callback = apply_cterm_fallbacks_without_truecolor })
autocmd("OptionSet", {
    group = cterm_fallback_group,
    pattern = "termguicolors",
    callback = apply_cterm_fallbacks_without_truecolor,
})
apply_cterm_fallbacks_without_truecolor()

-- Barbecue's devicons table lookup misses mini.icons' dynamic file mappings.
require("barbecue.theme").get_file_icon = function(filename)
    if not vim.g.icons_enabled then
        return nil
    end
    local icon, highlight = MiniIcons.get("file", filename)
    return { icon, highlight = highlight }
end
