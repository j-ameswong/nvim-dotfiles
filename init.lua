vim.g.mapleader = " "
vim.g.maplocalleader = "\\"

-- first, so the old names exist before anything calls them
require("config.compat")
require("config.options")
require("config.diagnostics")
require("config.lsp")
require("config.keymaps")
require("config.autocmds")
require("config.preview_buffers")
-- before lazy, so :PluginToggle still works when a plugin fails to load
require("config.plugin_toggle")
require("config.lazy")
