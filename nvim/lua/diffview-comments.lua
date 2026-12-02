local M = {}

-- The new-side pane in a working-tree Diffview is the real file buffer, so a
-- comment added there survives a Diffview refresh and carries the file path.
-- Unified (diff1) and historical revision buffers are excluded: their lines
-- are diff lines, not file lines.
local function new_side_buffer()
	local view = require("diffview.lib").get_current_view()
	if not view or not view.cur_entry then
		return nil, "not in a Diffview file"
	end

	local layout = view.cur_layout
	if not layout or not layout.a or not layout.b then
		return nil, "unsupported Diffview layout"
	end
	if vim.api.nvim_get_current_win() ~= layout.b.id then
		return nil, "move the cursor into the new-side pane"
	end

	local bufnr = layout.b.file.bufnr
	local name = vim.api.nvim_buf_get_name(bufnr)
	if name == "" or vim.startswith(name, "diffview://") then
		return nil, "the new side is not the working tree"
	end
	return bufnr
end

local function range_in_buffer(bufnr, start_line, end_line)
	if not vim.api.nvim_buf_is_valid(bufnr) then
		return false
	end
	local line_count = vim.api.nvim_buf_line_count(bufnr)
	return start_line >= 1 and end_line <= line_count
end

local function add_comment(start_line, end_line)
	local bufnr, err = new_side_buffer()
	if not bufnr then
		vim.notify("diffview-comments: " .. err, vim.log.levels.WARN)
		return
	end
	if not range_in_buffer(bufnr, start_line, end_line) then
		vim.notify("diffview-comments: the selection no longer matches the file; reselect the lines", vim.log.levels.WARN)
		return
	end

	require("herdr-nvim.ui").input_comment(function(text)
		-- The file can change while the prompt is open; captured line numbers
		-- then point past the end of the buffer.
		if not range_in_buffer(bufnr, start_line, end_line) then
			vim.notify(
				"diffview-comments: the file changed while the comment was being written; reselect the lines",
				vim.log.levels.WARN
			)
			return
		end
		local ok, id = pcall(require("herdr-nvim.comments").add, bufnr, start_line, end_line, text)
		if not ok then
			vim.notify("diffview-comments: " .. tostring(id), vim.log.levels.ERROR)
			return
		end
		require("herdr-nvim.ui").decorate(id)
		vim.notify(string.format(
			"Comment added: %s:%d-%d",
			vim.fn.fnamemodify(vim.api.nvim_buf_get_name(bufnr), ":~:."),
			start_line,
			end_line
		))
	end)
end

function M.comment_line()
	local line = vim.api.nvim_win_get_cursor(0)[1]
	add_comment(line, line)
end

function M.comment_selection()
	vim.cmd([[execute "normal! \<esc>"]])
	local start_line = vim.fn.line("'<")
	local end_line = vim.fn.line("'>")
	add_comment(math.min(start_line, end_line), math.max(start_line, end_line))
end

function M.in_diffview()
	return require("diffview.lib").get_current_view() ~= nil
end

return M
