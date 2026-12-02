local M = {}

local function run_git(args)
	local command = { "git", "-C", vim.fn.getcwd() }
	vim.list_extend(command, args)
	local result = vim.system(command, { text = true }):wait()
	return result.code == 0, vim.trim(result.stdout), vim.trim(result.stderr)
end

local function run_gh(args)
	local command = { "gh" }
	vim.list_extend(command, args)
	local result = vim.system(command, { cwd = vim.fn.getcwd(), text = true }):wait()
	return result.code == 0, vim.trim(result.stdout), vim.trim(result.stderr)
end

local function current_pr()
	local ok, out = run_gh({ "pr", "view", "--json", "number" })
	if not ok then
		return nil
	end
	local decoded_ok, data = pcall(vim.json.decode, out)
	return decoded_ok and tonumber(data.number) or nil
end

local function pr_info(number)
	local ok, out, err = run_gh({ "pr", "view", tostring(number), "--json", "number,baseRefName,title" })
	if not ok then
		return nil, err
	end
	local decoded_ok, data = pcall(vim.json.decode, out)
	if not decoded_ok then
		return nil, "could not parse gh output"
	end
	return data
end

local function close_diffviews()
	for _, view in ipairs(vim.list_extend({}, require("diffview.lib").views)) do
		pcall(function()
			view:close()
		end)
	end
end

function M.open(number)
	number = tonumber(number)
	if not number then
		number = current_pr()
	end
	if not number then
		vim.ui.input({ prompt = "PR number: " }, function(input)
			local parsed = tonumber(input)
			if parsed then
				M.open(parsed)
			end
		end)
		return
	end

	local info, err = pr_info(number)
	if not info then
		vim.notify("diffview-pr: " .. (err ~= nil and err ~= "" and err or "PR not found"), vim.log.levels.ERROR)
		return
	end
	if type(info.baseRefName) ~= "string" or info.baseRefName == "" then
		vim.notify("diffview-pr: gh returned no base branch", vim.log.levels.ERROR)
		return
	end

	-- Force the refspecs: a PR head can be force-pushed and a base branch can
	-- be rewritten, and a plain fetch refuses to update either.
	local fetched, _, fetch_err = run_git({
		"fetch",
		"--no-tags",
		"origin",
		"+refs/pull/" .. number .. "/head:refs/remotes/origin/pr/" .. number,
		"+refs/heads/" .. info.baseRefName .. ":refs/remotes/origin/" .. info.baseRefName,
	})
	if not fetched then
		vim.notify("diffview-pr: git fetch failed: " .. fetch_err, vim.log.levels.ERROR)
		return
	end

	close_diffviews()
	vim.cmd("DiffviewOpen origin/" .. info.baseRefName .. "...origin/pr/" .. number)
end

vim.api.nvim_create_user_command("DiffviewPR", function(opts)
	M.open(opts.args)
end, {
	nargs = "?",
	desc = "Review a GitHub pull request in Diffview",
	force = true,
})

return M
