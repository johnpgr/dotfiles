local M = {}

local function git(args)
	local command = { "git", "-C", vim.fn.getcwd() }
	vim.list_extend(command, args)
	return vim.system(command, { text = true }):wait()
end

local function git_output(args)
	local result = git(args)
	if result.code ~= 0 then
		return nil
	end
	return vim.trim(result.stdout)
end

-- Written by the SessionStart hook in ~/.claude/hooks/session-start-baseline.sh.
local function session_start_commit()
	local gitdir = git_output({ "rev-parse", "--absolute-git-dir" })
	if not gitdir then
		return nil
	end
	local ok, lines = pcall(vim.fn.readfile, vim.fs.joinpath(gitdir, "claude-session-start"))
	if not ok or not lines[1] then
		return nil
	end
	return lines[1]:match("^(%x+)")
end

-- The branch the session is meant to sync with: the team's development branch
-- when present, otherwise the remote default branch. A local-only repository
-- has no such reference, and the marker base is used as-is.
local function base_ref()
	for _, ref in ipairs({ "origin/development", "origin/HEAD" }) do
		if git({ "rev-parse", "--verify", "--quiet", ref }).code == 0 then
			return ref
		end
	end
	return nil
end

-- Commits from the reference branch inside the session range mean a sync
-- merge or rebase pulled in work that is not the session's own; the marker
-- base would then show that work too. Comparing the range with and without
-- the reference detects both, including a rebase (which leaves no merge).
local function reference_commits_in_range(start, reference)
	local total = git_output({ "rev-list", "--count", start .. "..HEAD" })
	local own = git_output({ "rev-list", "--count", start .. "..HEAD", "--not", reference })
	local total_count = tonumber(total)
	local own_count = tonumber(own)
	if not total_count or not own_count then
		return nil
	end
	return own_count < total_count
end

local function review_base()
	local start = session_start_commit()
	if not start then
		return nil, "working-tree"
	end

	local reference = base_ref()
	if not reference then
		return start, "session"
	end

	if reference_commits_in_range(start, reference) == false then
		return start, "session", reference
	end

	local branch = git_output({ "merge-base", "HEAD", reference })
	if branch and branch ~= "" then
		return branch, "branch", reference
	end

	return start, "unknown", reference
end

local function close_diffviews()
	for _, view in ipairs(vim.list_extend({}, require("diffview.lib").views)) do
		pcall(function()
			view:close()
		end)
	end
end

function M.open()
	if git_output({ "rev-parse", "--is-inside-work-tree" }) ~= "true" then
		vim.notify("agent-session-diff: not inside a git repository", vim.log.levels.WARN)
		return
	end

	local base, scope, reference = review_base()
	if scope == "branch" then
		vim.notify(
			"agent-session-diff: commits from " .. reference .. " entered the session (merge or rebase); showing branch scope",
			vim.log.levels.INFO
		)
	elseif scope == "unknown" then
		vim.notify(
			"agent-session-diff: could not separate " .. reference .. "'s changes from the session; showing the session base",
			vim.log.levels.WARN
		)
	end

	close_diffviews()
	if base and pcall(vim.cmd, "DiffviewOpen " .. base) then
		return
	end
	close_diffviews()
	vim.cmd("DiffviewOpen")
end

vim.api.nvim_create_user_command("DiffviewAgentChanges", M.open, {
	desc = "Open Diffview for the current agent session's changes",
	force = true,
})

return M
