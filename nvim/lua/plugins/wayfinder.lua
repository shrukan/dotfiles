-- wayfinder: find your way around a codebase (for Go: its CLI commands,
-- their flags and what their handlers call), loaded from the local checkout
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
	cmd = "Wayfinder",
	keys = {
		{ "<leader>oc", "<cmd>Wayfinder cmds<cr>", desc = "Command tree" },
	},
	opts = {},
}
