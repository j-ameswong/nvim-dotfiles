-- Neovim 0.13 renamed these vim.F helpers and 0.15 removes the old names.
-- bufferline, diffview and plenary still call if_nil, and rustaceanvim calls
-- npcall, with no upstream fix in the locked versions. Delete this file once
-- `rg "vim\.F\.(if_nil|npcall)" ~/.local/share/nvim/lazy` finds only fallbacks.
vim.F = vim.F or {}
vim.F.if_nil = vim.nonnil
vim.F.npcall = vim.npcall
