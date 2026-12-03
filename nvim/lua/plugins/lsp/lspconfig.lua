return {
	"neovim/nvim-lspconfig",
	dependencies = {
		"b0o/schemastore.nvim",
	},
	event = { "BufReadPre", "BufNewFile" },
	opts = {
		capabilities = {
			textDocument = {
				foldingRange = {
					dynamicRegistration = false,
					lineFoldingOnly = true,
				},
			},
		},
	},
	config = function()
		local opts = { noremap = true, silent = true }

		-- toggle inlay hints (start with true)
		vim.lsp.inlay_hint.enable(true)
		local toggle_inlay_hints = function()
			vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled())
		end

		local keymap = vim.keymap

		opts.desc = "Toggle inlay hints"
		keymap.set("n", "<leader>ch", toggle_inlay_hints, opts)

		-- Reload everything after code generation: buffers changed on disk, the
		-- language servers, and the linter's diagnostics, which a restart of the
		-- servers alone leaves in place (they belong to nvim-lint, not the LSP).
		opts.desc = "Reload buffers, LSP and lint"
		keymap.set("n", "<leader>sr", function()
			vim.cmd("checktime")
			vim.cmd("lsp restart")
			vim.cmd("silent! Lint")
		end, opts)

		-- Neovim's own LSP and diagnostics; peek, hover, references and calls
		-- are wayfinder's (plugins/wayfinder.lua)
		local function map(lhs, rhs, desc)
			keymap.set("n", lhs, rhs, { noremap = true, silent = true, desc = desc })
		end

		map("<leader>ca", vim.lsp.buf.code_action, "Available action(s)")
		map("<leader>cr", vim.lsp.buf.rename, "Rename")

		map("<leader>cD", vim.lsp.buf.definition, "Goto definition")
		map("<leader>cT", vim.lsp.buf.type_definition, "Goto type definition")

		map("<leader>cid", function()
			vim.diagnostic.jump({ count = 1, float = true })
		end, "Next diagnostic")
		map("<leader>ciD", function()
			vim.diagnostic.jump({ count = -1, float = true })
		end, "Previous diagnostic")
		map("<leader>ciw", "<cmd>Telescope diagnostics<CR>", "Workspace diagnostic(s)")
		map("<leader>cio", "<cmd>Telescope lsp_document_symbols<CR>", "Outline")

		local signs = { Error = " ", Warn = " ", Hint = "󰠠 ", Info = " " }
		for type, icon in pairs(signs) do
			local hl = "DiagnosticSign" .. type
			vim.fn.sign_define(hl, { text = icon, texthl = hl, numhl = "" })
		end

		-- configure lua server
		vim.lsp.config("lua_ls", {
			---@type lspconfig.settings.lua_ls
			settings = {
				Lua = {
					-- make the language server recognize "vim" global
					diagnostics = {
						globals = { "vim" },
					},
					hint = {
						enable = true,
						setType = true,
						paramType = true,
						paramName = "All",
						semicolon = "All",
						arrayIndex = "Disable",
					},
					completion = {
						callSnippet = "Replace",
					},
					codeLens = {
						enable = true,
					},
				},
			},
		})

		vim.lsp.enable("lua_ls")

		-- configure go server
		vim.lsp.config("gopls", {
			cmd = { "gopls" },
			-- Neovim turns file watching off on Linux, so gopls never learns about
			-- files changed on disk that are not open, such as generated code. With
			-- inotifywait installed (inotify-tools) the watcher is cheap.
			capabilities = {
				workspace = {
					didChangeWatchedFiles = { dynamicRegistration = true },
				},
			},
			settings = {
				gopls = {
					gofumpt = false,
					codelenses = {
						gc_details = false,
						generate = true,
						regenerate_cgo = true,
						run_govulncheck = true,
						test = true,
						tidy = true,
						upgrade_dependency = true,
						vendor = true,
					},
					experimentalPostfixCompletions = true,
					analyses = {
						unusedparams = true,
						unusedwrite = true,
						shadow = false,
						nilness = true,
						useany = true,
					},
					hints = {
						rangeVariableTypes = true,
						parameterNames = true,
						constantValues = true,
						assignVariableTypes = true,
						compositeLiteralFields = true,
						compositeLiteralTypes = true,
						functionTypeParameters = true,
					},
					staticcheck = true,
					semanticTokens = true,
					-- `**/` matters: plain "-node_modules" only skips the top-level one, so
					-- gopls would still walk every nested node_modules in a monorepo.
					directoryFilters = { "-.git", "-.vscode", "-.idea", "-.vscode-test", "-**/node_modules" },
					completeUnimported = true,
				},
			},
			init_options = {
				usePlaceholders = false,
			},
		})

		vim.lsp.enable("gopls")

		local install_path = vim.fn.stdpath("data") .. "/mason/packages/angular-language-server/node_modules"
		local ang = install_path .. "/@angular/language-server/node_modules"

		local cmd = {
			"ngserver",
			"--stdio",
			"--tsProbeLocations",
			install_path,
			"--ngProbeLocations",
			ang,
		}

		vim.lsp.config("angularls", {
			root_markers = { "angular.json", "nx.json" },
			on_new_config = function(new_config, _)
				new_config.cmd = cmd
			end,
		})

		vim.lsp.enable("angularls")

		-- configure servers for web development
		vim.lsp.config("ts_ls", {
			-- typescript-language-server reads this only from init_options; under
			-- settings it was ignored and tsserver ran on Node's default heap.
			init_options = {
				maxTsServerMemory = 4096,
			},
			---@type lspconfig.settings.ts_ls
			settings = {
				preferences = {
					includeInlayParameterTypeHints = "all",
					includeInlayFunctionParameterTypeHints = true,
					includeInlayVariableTypeHints = true,
					importModuleSpecifierPreference = "project-relative",
				},
			},
		})

		vim.lsp.enable("ts_ls")
		vim.lsp.enable("cssls")
		vim.lsp.enable("html")

		vim.lsp.config("emmet_language_server", {
			filetypes = {
				"css",
				"eruby",
				"html",
				"htmlangular",
				"javascript",
				"javascriptreact",
				"less",
				"sass",
				"scss",
				"pug",
				"typescriptreact",
			},
			init_options = {
				showSuggestionsAsSnippets = true,
			},
		})

		-- configure toml server
		vim.lsp.enable("taplo")

		vim.lsp.config("jsonls", {
			-- Build the schemastore catalog (~20ms) only when this server starts,
			-- not on every BufReadPre that loads lspconfig.
			before_init = function(_, config)
				config.settings.json.schemas = require("schemastore").json.schemas()
			end,
			---@type lspconfig.settings.jsonls
			settings = {
				json = {
					schemaStore = {
						enable = false,
						url = "",
					},
					validate = { enable = true },
				},
			},
		})

		vim.lsp.enable("jsonls")

		vim.lsp.config("yamlls", {
			-- Build the schemastore catalog (~20ms) only when this server starts,
			-- not on every BufReadPre that loads lspconfig.
			before_init = function(_, config)
				config.settings.yaml.schemas = require("schemastore").yaml.schemas()
			end,
			---@type lspconfig.settings.yamlls
			settings = {
				yaml = {
					schemaStore = {
						enable = false,
						url = "",
					},
					validate = true,
				},
			},
		})

		vim.lsp.enable("yamlls")

		-- configure docker server
		vim.lsp.enable("dockerls")

		vim.lsp.enable("docker_compose_language_service")

		vim.lsp.enable("bashls")

		vim.lsp.enable("marksman")

		vim.lsp.enable("templ")

		vim.lsp.enable("zuban")
	end,
}
