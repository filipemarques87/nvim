vim.pack.add({
	"https://github.com/neovim/nvim-lspconfig",
	"https://github.com/mason-org/mason.nvim",
	"https://github.com/stevearc/conform.nvim",
	{ src = "https://github.com/saghen/blink.cmp", version = vim.version.range("^1") },
})

vim.api.nvim_create_autocmd("LspAttach", {
	callback = function(ev)
		local opts = { buffer = ev.buf, silent = true }
		local client = vim.lsp.get_client_by_id(ev.data.client_id)

		-- Neovim already provides these by default:
		--   K hover · grn rename · gra code action · grr references · gri implementation
		--   grt type definition · gO document symbols · <C-s> (insert) signature help
		--   ]d / [d next/prev diagnostic · <C-w>d diagnostic float
		vim.keymap.set("n", "gd", vim.lsp.buf.definition, opts)
		vim.keymap.set("n", "gdd", vim.lsp.buf.declaration, opts)
		vim.keymap.set("n", "gdn", function()
			vim.diagnostic.jump({ count = 1 })
		end, opts)
		vim.keymap.set("n", "gdp", function()
			vim.diagnostic.jump({ count = -1 })
		end, opts)
		vim.keymap.set("n", "gds", vim.diagnostic.open_float, opts)
		vim.keymap.set("n", "<leader>da", vim.diagnostic.setloclist, opts)

		-- Server capabilities spec:
		-- https://microsoft.github.io/language-server-protocol/specifications/lsp/3.17/specification/#serverCapabilities
		if client.server_capabilities.documentHighlightProvider then
			vim.api.nvim_create_augroup("lsp_document_highlight", { clear = true })
			vim.api.nvim_clear_autocmds({ buffer = ev.buf, group = "lsp_document_highlight" })
			vim.api.nvim_create_autocmd("CursorHold", {
				callback = vim.lsp.buf.document_highlight,
				buffer = ev.buf,
				group = "lsp_document_highlight",
				desc = "Document Highlight",
			})
			vim.api.nvim_create_autocmd("CursorMoved", {
				callback = vim.lsp.buf.clear_references,
				buffer = ev.buf,
				group = "lsp_document_highlight",
				desc = "Clear All the References",
			})
		end
	end,
})

vim.lsp.config("lua_ls", {
	settings = {
		Lua = {
			runtime = {
				version = "LuaJIT",
			},
			diagnostics = {
				globals = { "vim" },
			},
			workspace = {
				library = {
					vim.env.VIMRUNTIME,
					-- For LSP Settings Type Annotations: https://github.com/neovim/nvim-lspconfig#lsp-settings-type-annotations
					vim.api.nvim_get_runtime_file("lua/lspconfig", false)[1],
				},
			},
			telemetry = { enable = false },
		},
	},
})

vim.lsp.config("basedpyright", {
	settings = {
		basedpyright = {
			analysis = {
				-- "recommended" (basedpyright's default) is very strict; "standard" matches pyright
				typeCheckingMode = "standard",
			},
		},
	},
})

-- jdtls itself must run on Java 25+; the JDK your projects build with is unaffected
-- (set it per project in pom.xml / build.gradle, or via java.configuration.runtimes)
-- lombok: load Mason's bundled lombok.jar as a java agent. lspconfig's jdtls cmd reads
-- JDTLS_JVM_ARGS from nvim's own environment (not cmd_env), so it is set here
local lombok_jar = vim.fn.stdpath("data") .. "/mason/packages/jdtls/lombok.jar"
if vim.uv.fs_stat(lombok_jar) then
	vim.env.JDTLS_JVM_ARGS = "-javaagent:" .. lombok_jar
end

vim.lsp.config("jdtls", {
	cmd_env = { JAVA_HOME = "/usr/lib/jvm/java-25-openjdk-amd64" },
	settings = {
		java = {
			-- Eclipse translation of the team's IntelliJ code style (kept outside this repo)
			format = {
				settings = {
					url = vim.fn.expand("~/tools/P_OPS_code_formatter_eclipse.xml"),
					profile = "P-OPS",
				},
			},
			-- IntelliJ IMPORT_LAYOUT_TABLE: static, all other, javax, java ("#" = static, "" = rest)
			completion = { importOrder = { "#", "", "javax", "java" } },
			-- CLASS_COUNT_TO_USE_IMPORT_ON_DEMAND=5000 (never use * imports); static uses IntelliJ default 3
			sources = { organizeImports = { starThreshold = 5000, staticStarThreshold = 3 } },
		},
	},
})

vim.lsp.enable({ "lua_ls", "gopls", "basedpyright", "jdtls" })

vim.diagnostic.config({
	underline = true,
	virtual_text = true,
	severity_sort = true,
	signs = true,
})

-- autocomplete: lazy load on first insert mode entry (may not necessary)
local group = vim.api.nvim_create_augroup("BlinkCmpLazyLoad", { clear = true })
vim.api.nvim_create_autocmd("InsertEnter", {
	pattern = "*",
	group = group,
	once = true,
	callback = function()
		require("blink.cmp").setup({
			appearance = {
				nerd_font_variant = "mono",
				use_nvim_cmp_as_default = true,
			},
			completion = {
				documentation = { auto_show = true },
			},
			sources = {
				default = { "lsp", "path", "snippets", "buffer" },
			},
			fuzzy = { implementation = "prefer_rust_with_warning" },
		})
	end,
})

require("mason").setup()

-- code format
require("conform").setup({
	formatters_by_ft = {
		lua = { "stylua" },
		go = { "goimports", "gofumpt" },
		sql = { "sqruff" },
		python = { "ruff_organize_imports", "ruff_format" },
	},
})

vim.keymap.set({ "n", "v" }, "grf", function()
	require("conform").format({
		lsp_fallback = true,
		async = false,
		timeout_ms = 3000,
	})
end, { desc = "Format file or range (conform)" })
