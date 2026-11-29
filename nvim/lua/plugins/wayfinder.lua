-- wayfinder: find your way around a codebase (for Go: its CLI commands,
-- their flags and what their handlers call, and a package's API and how
-- the module uses it), loaded from the local checkout
-- while it is being developed.
local dir = vim.fn.expand("~/projects/shrukan/wayfinder")

return {
	dir = dir,
	name = "wayfinder",
	-- absent on other machines and in the nvim-docker image
	cond = vim.fn.isdirectory(dir) == 1,
	dependencies = { "MunifTanjim/nui.nvim" },
	-- the Go analyzer is a binary the plugin calls; `:Lazy build wayfinder`
	-- reinstalls it after changing the Go side
	build = "go install ./cmd/wayfinder-go",
	-- not lazy: it only defines :Wayfinder at startup, and :checkhealth
	-- wayfinder and :help wayfinder need it loaded
	lazy = false,
	keys = {
		{ "<leader>ow", "<cmd>Wayfinder<cr>", desc = "Explore the module" },
		{ "<leader>of", "<cmd>Wayfinder flow<cr>", desc = "Flow from this function" },
		{ "<leader>oc", "<cmd>Wayfinder cmds<cr>", desc = "Command tree" },
		{ "<leader>op", "<cmd>Wayfinder pkg<cr>", desc = "Package of this file" },
		{ "<leader>oP", "<cmd>Wayfinder pkgs<cr>", desc = "Find a package" },
		{ "<leader>oo", "<cmd>Wayfinder objects<cr>", desc = "Objects of this function" },
	},
	opts = {},
}
