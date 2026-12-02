local root_names = { ".git", "Makefile", "flake.nix" }
local root_cache = {}

local function buffer_directory(buf)
	if vim.bo[buf].filetype == "oil" then
		local ok, dir = pcall(require("oil").get_current_dir, buf)
		return ok and dir or nil
	end
	local path = vim.api.nvim_buf_get_name(buf)
	return path ~= "" and vim.fs.dirname(path) or nil
end

-- false marks a directory with no marker root, so the upward walk runs once per directory.
local function find_root(directory)
	local root = root_cache[directory]
	if root == nil then
		local marker = vim.fs.find(root_names, { path = directory, upward = true })[1]
		root = marker and vim.fs.dirname(marker) or false
		root_cache[directory] = root
	end
	return root or nil
end

local M = {}

-- Doom's search scope: the current buffer's project root, or its directory outside a project.
function M.project_root()
	local directory = buffer_directory(vim.api.nvim_get_current_buf()) or vim.fn.getcwd()
	return find_root(directory) or directory
end

local function set_root()
	local directory = buffer_directory(vim.api.nvim_get_current_buf())
	local root = directory and find_root(directory)
	if root then
		vim.fn.chdir(root)
	end
end

vim.api.nvim_create_autocmd("BufEnter", {
	group = vim.api.nvim_create_augroup("AutoRoot", {}),
	nested = true, -- chdir() only fires DirChanged from a nested autocmd; fff's index follows that event
	callback = set_root,
})

vim.api.nvim_create_autocmd("User", {
	pattern = "OilEnter",
	nested = true,
	callback = function(ev)
		local ok, dir = pcall(require("oil").get_current_dir, ev.data.buf)
		local root = ok and dir and find_root(dir)
		if root then
			vim.fn.chdir(root)
		end
	end,
})

return M
