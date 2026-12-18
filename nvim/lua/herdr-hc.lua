-- herdr-nvim annotations over herdr-core (`hc`): the desktop app's terminals
-- carry HC_TERMINAL_ID/HC_TERMINAL_SOCKET instead of herdr's HERDR_* env, and
-- the old `herdr` CLI talks to another server. Inside an hc terminal, list
-- agents with `hc ls` and send comments with `hc send`; elsewhere the plugin's
-- own herdr calls stay as they were.
local M = {}

local agents = require("herdr-nvim.agents")
local dispatch = require("herdr-nvim.dispatch")

if agents.__herdr_hc then return end
agents.__herdr_hc = true

local AGENT_KINDS = {
	["claude-code"] = true,
	claude = true,
	codex = true,
	opencode = true,
	pi = true,
	copilot = true,
	cursor = true,
	agy = true,
	gemini = true,
	amp = true,
	agent = true,
}

local orig_list, orig_resolve, orig_send = agents.list, agents.resolve, dispatch.send

local function run(argv)
	local r = vim.system(argv, { text = true }):wait()
	return r.code or 1, r.stdout or "", r.stderr or ""
end

local function decode(text)
	local ok, value = pcall(vim.json.decode, text)
	if ok and type(value) == "table" then return value end
	return nil
end

local function active()
	return vim.env.HC_TERMINAL_ID ~= nil and vim.env.HC_TERMINAL_ID ~= "" and vim.fn.executable("hc") == 1
end

local function get_terminal(address)
	local code, out = run({ "hc", "get", address, "--json" })
	if code ~= 0 then return nil end
	return decode(out)
end

local own_tab = nil

function agents.list(exec)
	if not active() then return orig_list(exec) end
	local own = vim.env.HC_TERMINAL_ID
	local own_info = get_terminal(own) or {}
	local own_labels = own_info.labels or {}
	own_tab = own_labels["herdr.tab"]
	local own_space = own_labels["herdr.space"]
	local argv = { "hc", "ls", "--json" }
	if own_space then
		argv[#argv + 1] = "--label"
		argv[#argv + 1] = "herdr.space=" .. own_space
	end
	local code, out, err = run(argv)
	if code ~= 0 then
		return nil, "hc ls failed: " .. (err ~= "" and err or ("exit " .. code))
	end
	local doc = decode(out)
	if not doc or type(doc.terminals) ~= "table" then
		return nil, "hc ls: unparseable JSON"
	end
	local list = {}
	for _, t in ipairs(doc.terminals) do
		local addr = t.address
		local kind = t.agent or "unknown"
		if addr and addr ~= own and (t.status ~= nil or AGENT_KINDS[kind]) then
			local info = get_terminal(addr) or {}
			local labels = info.labels or {}
			local st = info.status
			local state = type(st) == "table" and st.state
				or (type(st) == "string" and st)
				or (type(t.status) == "string" and t.status)
				or "unknown"
			local title = info.title
			if type(title) ~= "string" or title == "" then title = kind end
			table.insert(list, {
				pane_id = addr,
				workspace_id = labels["herdr.space"] or own_space or "",
				tab_id = labels["herdr.tab"] or "",
				kind = kind,
				status = state,
				cwd = info.cwd or t.cwd or "",
				title = title,
			})
		end
	end
	table.sort(list, function(x, y) return x.title < y.title end)
	return list
end

function agents.resolve(list)
	if not active() then return orig_resolve(list) end
	if #list == 1 then return list[1] end
	local tab = own_tab or vim.env.HERDR_TAB_ID
	if tab then
		local in_tab = {}
		for _, a in ipairs(list) do
			if a.tab_id == tab then table.insert(in_tab, a) end
		end
		if #in_tab == 1 then return in_tab[1] end
	end
	return nil
end

function dispatch.send(pane_id, text, opts, exec)
	if not active() then return orig_send(pane_id, text, opts, exec) end
	-- hc send pastes and presses Enter; herdr-core has no paste-without-Enter call,
	-- so both `as` and `aS` submit.
	local code, _, err = run({ "hc", "send", "--", pane_id, text })
	if code ~= 0 then
		return false, "hc send failed: " .. (err ~= "" and err or ("exit " .. code))
	end
	return true
end

return M
