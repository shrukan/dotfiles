local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"

if not vim.loop.fs_stat(lazypath) then
	local lazyrepo = "https://github.com/folke/lazy.nvim.git"
	local out = vim.fn.system({
		"git",
		"clone",
		"--filter=blob:none",
		"--branch=stable",
		lazyrepo,
		lazypath,
	})

	if vim.v.shell_error ~= 0 then
		vim.api.nvim_echo({
			{ "Failed to clone lazy.nvim:\n", "ErrorMsg" },
			{ out, "WarningMsg" },
			{ "\nPress any key to exit..." },
		}, true, {})
		vim.fn.getchar()
		os.exit(1)
	end
end

vim.opt.rtp:prepend(lazypath)

require("lazy").setup({
	spec = {
		{ import = "plugins.colorschemes" },
		{ import = "plugins.lsp" },
		{ import = "plugins.dap" },
		{ import = "plugins" },
	},
	install = {
		missing = not vim.g.offline,
	},
	checker = {
		enabled = not vim.g.offline,
		notify = false,
	},
	-- Without "packspec": lazy cannot parse the newer pkg.json format (a list of
	-- dependencies, as nvim-dap-view ships). The error aborts the install
	-- midway, so every plugin's build step (fzf-native's make, ...) is skipped.
	pkg = {
		sources = { "lazy", "rockspec" },
	},
	-- my own plugins come from their local checkout where there is one (to
	-- develop them), else from GitHub
	dev = {
		path = "~/projects/shrukan",
		patterns = { "shrukan" },
		fallback = true,
	},
})
