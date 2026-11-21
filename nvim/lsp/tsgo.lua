-- The LSP mode requires TypeScript 7; an older project-local tsc rejects the
-- --lsp option, so those projects use the global compiler instead.
local function project_tsc(root_dir)
	local compiler = vim.fs.joinpath(root_dir, "node_modules", ".bin", "tsc")
	if vim.fn.executable(compiler) ~= 1 then
		return nil
	end

	local manifest_path = vim.fs.joinpath(root_dir, "node_modules", "typescript", "package.json")
	local manifest_file = io.open(manifest_path, "r")
	if not manifest_file then
		return nil
	end
	local manifest = manifest_file:read("*a")
	manifest_file:close()

	local ok, decoded = pcall(vim.json.decode, manifest)
	if not ok or type(decoded.version) ~= "string" then
		return nil
	end
	local major = tonumber(decoded.version:match("^%d+"))
	if not major or major < 7 then
		return nil
	end

	return compiler
end

return {
	cmd = function(dispatchers, config)
		local root = config.root_dir or vim.fn.getcwd()
		local compiler = project_tsc(root) or vim.fn.exepath("tsc")
		if compiler == "" then
			vim.notify("tsgo: no project-local tsc >= 7 and no global tsc on PATH", vim.log.levels.WARN)
			return nil
		end
		return vim.lsp.rpc.start({ compiler, "--lsp", "--stdio" }, dispatchers)
	end,
	filetypes = { "javascript", "javascriptreact", "typescript", "typescriptreact" },
	-- Content mappers (such as Reylo's .sql imports) run only when the client permits external code.
	init_options = { runExternalCode = true },
	root_markers = {
		{ "package-lock.json", "yarn.lock", "pnpm-lock.yaml", "bun.lock", "bun.lockb" },
		{ "tsconfig.json", "jsconfig.json", "package.json" },
		".git",
	},
	capabilities = require("blink.cmp").get_lsp_capabilities(),
}
