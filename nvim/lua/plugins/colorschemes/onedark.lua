return {
	"navarasu/onedark.nvim",
	priority = 1000,
	lazy = false,
	config = function()
		local style = "deep"
		require("onedark").setup({
			style = style,
			colors = {
				green = "#00bb5a",
				fg = "#b7c6e2",
			},
			highlights = {
				["@nospell"] = { fg = "none" },
				["@spell"] = { fg = "none" },
			},
		})
		-- onedark switches itself to its light style whenever it loads while
		-- 'background' is light, and keeps it from then on. Neovim reloads the
		-- current colorscheme when 'background' changes, so a themery switch to
		-- a light theme (its `before` sets background=light) leaves onedark
		-- light for good, bright even after background=dark. Restore the style
		-- before every load on a dark background.
		vim.api.nvim_create_autocmd("ColorSchemePre", {
			pattern = "onedark",
			callback = function()
				if vim.o.background == "dark" then
					require("onedark").set_options("style", style)
				end
			end,
		})
	end,
}
