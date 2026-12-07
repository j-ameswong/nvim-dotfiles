-- Locked defaults: ../../../plugin-defaults/bufferline.nvim.md @ 655133c3b4c3e5e05ec549b9f8cc2894ac6f51b3
return {
	"akinsho/bufferline.nvim",
	enabled = true,
	version = "*",
	dependencies = "nvim-tree/nvim-web-devicons",
	opts = function()
		local none = require("bufferline.groups").separator.none
		local preview_buffers = require("config.preview_buffers")
		return {
			options = {
				-- Selected buffers are italic by default; keep italics for preview buffers.
				style_preset = require("bufferline").style_preset.no_italic,

				-- Ensure the bar hides if the only visible buffer is filtered out
				auto_toggle_bufferline = true,

				custom_filter = function(buf_number, buf_numbers)
					-- 1. Filter out the "netrw" filetype (the default directory viewer)
					if vim.bo[buf_number].filetype == "netrw" then
						return false
					end

					-- 2. Filter out buffers with no name (the [blank] or [No Name] buffers)
					-- CAUTION: This might hide a new 'Untitled' file you just created.
					-- If you only want to hide the directory view, remove this block.
					if vim.fn.bufname(buf_number) == "" then
						return false
					end

					return true
				end,

				-- Preview buffers (see lua/config/preview_buffers.lua) end in an
				-- asterisk, because terminals without italics (tmux with
				-- screen-256color) drop the italic highlight below.
				name_formatter = function(buf)
					if preview_buffers.is_preview(buf.bufnr) then
						return buf.name .. "*"
					end
				end,

				-- The previews form a group so their names get their own highlight:
				-- bufferline escapes highlight codes returned by name_formatter.
				-- Groups sort by position, so ungrouped is redefined first to keep
				-- the preview last.
				groups = {
					items = {
						{ name = "ungrouped", separator = { style = none } },
						{
							name = "preview",
							highlight = { italic = true },
							separator = { style = none },
							matcher = function(buf)
								return preview_buffers.is_preview(buf.id)
							end,
						},
					},
				},
			},
		}
	end,
	keys = {
		-- Existing keys (cycle, pick, etc.)
		{ "<S-h>", "<cmd>BufferLineCyclePrev<cr>", desc = "Prev Buffer" },
		{ "<S-l>", "<cmd>BufferLineCycleNext<cr>", desc = "Next Buffer" },
		-- Close directionally
		{ "<leader>br", "<cmd>BufferLineCloseRight<cr>", desc = "Delete Buffers to the Right" },
		{ "<leader>bl", "<cmd>BufferLineCloseLeft<cr>", desc = "Delete Buffers to the Left" },
		{ "<leader>bo", "<cmd>BufferLineCloseOthers<cr>", desc = "Delete Other Buffers" },
		{ "<leader>bc", "<cmd>BufferLinePickClose<cr>", desc = "Delete Buffer (Pick)" },
	},
	lazy = false,
}
