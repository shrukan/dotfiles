-- wayfinder: find your way around a Go codebase (its packages, commands,
-- flows and what a function works with). From GitHub, or from the local
-- checkout in ~/projects/shrukan where there is one (lazy's dev option).
return {
	"shrukan/wayfinder",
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
		{ "<leader>oi", "<cmd>Wayfinder impact<cr>", desc = "Impact of this branch" },
		-- peek, hover and references (they replaced lspsaga's)
		{ "<leader>cd", "<cmd>Wayfinder peek<cr>", desc = "Peek definition" },
		{ "<leader>ct", "<cmd>Wayfinder peek type<cr>", desc = "Peek type definition" },
		{ "<leader>ce", "<cmd>Wayfinder hover<cr>", desc = "Show documentation" },
		{ "<leader>cfa", "<cmd>Wayfinder refs<cr>", desc = "All" },
		{ "<leader>cfd", "<cmd>Wayfinder refs definition<cr>", desc = "Definition(s)" },
		{ "<leader>cfr", "<cmd>Wayfinder refs references<cr>", desc = "Reference(s)" },
		{ "<leader>cfi", "<cmd>Wayfinder refs implementations<cr>", desc = "Implementation(s)" },
		{ "<leader>cci", "<cmd>Wayfinder flow callers<cr>", desc = "Incoming" },
		{ "<leader>cco", "<cmd>Wayfinder flow<cr>", desc = "Outgoing" },
	},
	opts = {},
}
