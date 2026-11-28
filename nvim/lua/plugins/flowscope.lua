-- flowscope: views of how a Go codebase is wired (its CLI command tree, for
-- now), loaded from the local checkout while it is being developed.
local dir = vim.fn.expand("~/projects/shrukan/flowscope")

return {
	dir = dir,
	name = "flowscope",
	-- absent on other machines and in the nvim-docker image
	cond = vim.fn.isdirectory(dir) == 1,
	dependencies = { "MunifTanjim/nui.nvim" },
	-- the analyzer is a Go binary the plugin calls; `:Lazy build flowscope`
	-- reinstalls it after changing the Go side
	build = "go install ./cmd/flowscope",
	cmd = "Flowscope",
	keys = {
		{ "<leader>oc", "<cmd>Flowscope cmds<cr>", desc = "Command tree" },
	},
	opts = {},
}
