local M = {}

local branch_icon = vim.g.icons_enabled and (vim.fn.nr2char(0xe725) .. " ") or ""

local function match_winbar_highlights()
	vim.api.nvim_set_hl(0, "StatusLine", { link = "WinBar" })
	vim.api.nvim_set_hl(0, "StatusLineNC", { link = "WinBar" })
end

match_winbar_highlights()
vim.api.nvim_create_autocmd("ColorScheme", {
	group = vim.api.nvim_create_augroup("StatuslineHighlights", { clear = true }),
	callback = match_winbar_highlights,
})

local function statusline_bufnr()
	local win = vim.g.statusline_winid or vim.api.nvim_get_current_win()
	return vim.api.nvim_win_get_buf(win)
end

function M.lsp_clients()
	local names = {}
	for _, client in ipairs(vim.lsp.get_clients({ bufnr = statusline_bufnr() })) do
		names[#names + 1] = client.name
	end
	if #names == 0 then
		return ""
	end
	table.sort(names)
	return " [" .. table.concat(names, ", ") .. "]"
end

-- Branch and buffer diff counts come from gitsigns' per-buffer status, so no
-- git process runs on redraw.
function M.git()
	local status = vim.b[statusline_bufnr()].gitsigns_status_dict
	if not status then
		return ""
	end

	local parts = {}
	if status.head and status.head ~= "" then
		table.insert(parts, branch_icon .. status.head)
	end

	local added = status.added or 0
	local changed = status.changed or 0
	local removed = status.removed or 0
	if added + changed + removed > 0 then
		table.insert(parts, "+" .. added)
		table.insert(parts, "~" .. changed)
		table.insert(parts, "-" .. removed)
	end

	if #parts == 0 then
		return ""
	end
	return "  " .. table.concat(parts, " ")
end

-- Comments are workspace-wide, not buffer-local.
function M.comments()
	local pending = require("herdr-nvim").statusline()
	if pending == "" then
		return ""
	end
	return "  " .. pending
end

-- The winbar already shows the path, so drop it from the statusline and use the
-- space for repository and review state instead.
local segments = "%{v:lua.require('statusline').git()}%{v:lua.require('statusline').comments()}"
local statusline = vim.o.statusline
local path_start, path_end = statusline:find("%<%f", 1, true)
if path_start then
	statusline = statusline:sub(1, path_start - 1) .. "%<" .. segments .. statusline:sub(path_end + 1)
else
	statusline = segments .. statusline:gsub("%%f", "", 1)
end
vim.o.statusline = statusline:gsub("%%=", "%%{v:lua.require('statusline').lsp_clients()}%%=", 1)

vim.api.nvim_create_autocmd({ "LspAttach", "LspDetach" }, {
	group = vim.api.nvim_create_augroup("LspStatusline", { clear = true }),
	-- LspDetach runs before the client is removed from the buffer.
	callback = vim.schedule_wrap(function()
		vim.cmd.redrawstatus()
	end),
})

return M
