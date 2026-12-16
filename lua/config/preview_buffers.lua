-- Preview buffers: a file opened by ordinary navigation (:edit, a picker, the
-- file tree, go to definition, quickfix) is the preview until it is pinned.
-- There is at most one preview: opening another file replaces it. Editing a
-- buffer, or pinning it with <leader>bp, makes it permanent.
local M = {}

-- vim.b.preview is true while the buffer is a preview and false once pinned.
-- It stays nil for buffers this never classified, such as the files given on
-- the command line, which are therefore permanent. :bdelete clears it, so a
-- deleted buffer that is opened again starts as a preview.

---@param buf integer?
local function resolve(buf)
  return (buf == nil or buf == 0) and vim.api.nvim_get_current_buf() or buf
end

---@param buf integer?
---@return boolean
function M.is_preview(buf)
  buf = resolve(buf)
  return vim.api.nvim_buf_is_valid(buf) and vim.b[buf].preview == true and vim.bo[buf].buftype == ""
end

---@param buf integer?
function M.pin(buf)
  buf = resolve(buf)
  if not vim.api.nvim_buf_is_valid(buf) then
    return
  end
  local was_preview = vim.b[buf].preview == true
  vim.b[buf].preview = false
  if was_preview then
    vim.cmd.redrawtabline()
  end
end

local function is_file(buf)
  local name = vim.api.nvim_buf_get_name(buf)
  return name ~= "" and not name:match("^%a[%w+.-]*://") and vim.fn.isdirectory(name) == 0
end

-- Diffview keeps the working-tree buffers it opened and reuses them when you
-- move between files, so nothing is deleted while its tab is current.
local function in_diffview()
  local lib = package.loaded["diffview.lib"]
  return lib ~= nil and lib.get_current_view() ~= nil
end

local function shown_in_normal_window(buf)
  for _, win in ipairs(vim.fn.win_findbuf(buf)) do
    if vim.api.nvim_win_get_config(win).relative == "" then
      return true
    end
  end
  return false
end

-- Make buf the only preview: the previous one is deleted, or pinned when a
-- window still shows it or it has unsaved changes.
local function replace_previous(buf)
  if not M.is_preview(buf) or not shown_in_normal_window(buf) or in_diffview() then
    return
  end
  for _, other in ipairs(vim.api.nvim_list_bufs()) do
    if other ~= buf and M.is_preview(other) then
      if vim.bo[other].modified or #vim.fn.win_findbuf(other) > 0 then
        M.pin(other)
      else
        pcall(vim.cmd.bdelete, other)
      end
    end
  end
end

local group = vim.api.nvim_create_augroup("config_preview_buffers", { clear = true })

-- Pickers and the file tree show a buffer before they list it, so BufAdd can
-- come after BufWinEnter. Both are handled, deferred until the open finishes.
vim.api.nvim_create_autocmd("BufAdd", {
  group = group,
  callback = function(args)
    if vim.v.vim_did_enter == 1 and vim.b[args.buf].preview == nil and is_file(args.buf) then
      vim.b[args.buf].preview = true
      vim.schedule(function()
        replace_previous(args.buf)
      end)
    end
  end,
})

vim.api.nvim_create_autocmd("BufWinEnter", {
  group = group,
  callback = function(args)
    vim.schedule(function()
      replace_previous(args.buf)
    end)
  end,
})

-- OptionSet leaves args.buf at 0. For 'modified', Neovim makes the changed
-- buffer current while the callback runs, even if it is in the background.
vim.api.nvim_create_autocmd("OptionSet", {
  group = group,
  pattern = "modified",
  callback = function()
    if vim.bo.modified then
      M.pin()
    end
  end,
})

vim.keymap.set("n", "<leader>bp", M.pin, { desc = "Pin Buffer" })

return M
