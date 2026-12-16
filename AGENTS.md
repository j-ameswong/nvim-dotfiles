# AGENTS.md

A personal Neovim configuration (Neovim 0.13, lazy.nvim, LuaJIT). The repo
lives at `~/.config/nvim`, so **every change takes effect the next time
Neovim starts**, including in the user's own editor. There is no build step
and no test suite. Verify changes with the headless checks under
[Verifying changes](#verifying-changes).

Read `README.md` too. It is the short, user-facing description of the same
features. When you change behaviour that it describes, update it in the same
style: short prose paragraphs, no bullet lists.

## Layout

```
init.lua                    leaders, then requires lua/config/* in a fixed order
lua/config/
  compat.lua                old vim.F names that plugins still call (removed in 0.15)
  options.lua               vim.opt settings
  diagnostics.lua           vim.diagnostic.config
  lsp.lua                   python3_host_prog, native vim.lsp.config servers (solargraph)
  keymaps.lua               global keymaps (plugin-specific ones live in the spec's `keys`)
  autocmds.lua              FileType -> vim.treesitter.start for an explicit filetype list
  preview_buffers.lua       "preview buffer" system (see below); returns a module
  plugin_toggle.lua         :PluginToggle UI (see below)
  lazy.lua                  bootstraps lazy.nvim and imports each lua/plugins/<group>
lua/plugins/<group>/*.lua   one lazy.nvim spec file per feature, grouped by purpose
ftplugin/*.lua              filetype-local options (2-space indent for web filetypes, norg)
plugin-defaults/*.md        GENERATED upstream config sources at the locked commit
scripts/update-plugin-defaults.py   regenerates plugin-defaults/ and spec headers
lazy-lock.json              lazy.nvim lockfile, committed
```

Plugin groups are `appearance`, `editing`, `git`, `infrastructure`,
`language` and `navigation`. `lua/config/lazy.lua` imports each group
explicitly, so **a new group directory also needs a new
`{ import = "plugins.<group>" }` line** or its specs are silently ignored.

### Load order matters

`init.lua` sets `mapleader`/`maplocalleader` first, then loads config modules,
then lazy.nvim last. Two ordering constraints are deliberate:

- `config.plugin_toggle` is required **before** `config.lazy`, so
  `:PluginToggle` still works when a plugin spec throws during load. Keep it
  that way. It is the user's tool for recovering from a broken plugin.
- `config.preview_buffers` is required before lazy because plugin specs
  (`bufferline`, `neo-tree`) `require("config.preview_buffers")`.

Code in `lua/config/*` runs before any plugin is loaded. It must not
`require` a plugin at top level. Use a guard (`vim.fn.exists(...)`,
`package.loaded[...]`, `pcall(require, ...)`) or defer the call into a
callback, as `keymaps.lua` does for llama.vim.

## Plugin spec conventions (required by tooling)

Every spec file must follow this shape. `:PluginToggle` and
`update-plugin-defaults.py` both parse these files as text:

```lua
-- Locked defaults: ../../../plugin-defaults/<plugin>.md @ <commit>   <- generated, keep at top
return {
	"owner/repo",          -- the repo string ALONE on its line, ending in a comma
	enabled = true,        -- ALWAYS on the very next line, a literal true/false
	...
}
```

- **`enabled = true,` must be the line directly after `"owner/repo",`.**
  `:PluginToggle` finds the spec with the pattern `^%s*["']owner/repo["'],%s*$`
  and rewrites the next line. If the flag is missing it inserts one. If the
  flag is anything else (a function, a condition, or inline as in
  `{ "owner/repo", enabled = true }`), the plugin shows as `?` and cannot be
  toggled. Multi-spec files (`return { { ... }, { ... } }`) are fine as long
  as each spec follows the rule.
- `locate()` takes the **first** line in the file that matches the repo
  pattern. Do not put a top-level spec's repo string on its own line earlier
  in the same file, for example as a bare dependency entry above it. Inline
  dependency tables like `{ "mason-org/mason.nvim", opts = {} },` don't match
  and are safe.
- For `:PluginToggle`'s dependency scan, code in a spec file belongs to the
  spec whose repo line comes before it. Code above the first spec belongs to
  the first spec. Helper code at the top of a file therefore counts as "used
  by" that file's first spec.
- **Never hand-edit the `-- Locked defaults:` header lines.** The script
  deletes every line that starts with `-- Locked defaults: ` and puts fresh
  ones at the top of the file. Anything else you write with that prefix is
  lost, and a header put lower in the file moves back to the top.
- Prefer `opts = {...}` (or `opts = function() ... end`) over `config` when the
  plugin follows the `setup(opts)` convention. Use `init` for Vim-global
  plugins that read `vim.g.*` before load (see `llama.lua`, `vimtex.lua`,
  `neoformat.lua`).
- Plugin-specific keymaps go in the spec's `keys = {...}` (this also
  lazy-loads the plugin). Global, plugin-free keymaps go in
  `lua/config/keymaps.lua`.
- Lua comments in specs that copy upstream boilerplate are tolerated, but
  new comments should explain *why* (see `kotlin.lua`, `mason.lua`,
  `onedark.lua` for the house style).

### Formatting

No formatter or linter is configured or installed (no stylua, selene,
luacheck or lua-language-server on `PATH`). Indentation is mixed: some files
use tabs, others 2 or 4 spaces. **Match the indentation of the file you are
editing.** Don't reformat whole files, because it buries the real change in
the diff.

## `plugin-defaults/` and the update script

Each spec's header points to `plugin-defaults/<plugin>.md`, a snapshot of
that plugin's upstream configuration source at the exact locked commit. It
holds the Lua defaults table verbatim, plus helper source needed to make sense
of computed defaults, `doc/*.txt` for Vimscript plugins, and the upstream
license. The snapshots are **references**: never edit them, and change
behaviour through the spec's `opts`/`init`/`config`.

**Use them.** Before you set or change a plugin option, grep the snapshot for
the option name. It is the authoritative source for what the installed
version accepts. Option names drift between versions, so don't rely on
memory or on upstream `main`. The files are large (some are thousands of
lines), so grep them instead of reading them whole:

```sh
rg -n "follow_current_file" plugin-defaults/neo-tree.nvim.md
```

### After `:Lazy update` (or any change to `lazy-lock.json`)

```sh
python3 scripts/update-plugin-defaults.py
```

The script:

1. For each plugin in `SOURCES` that is also in `lazy-lock.json`, checks that
   the checkout in `~/.local/share/nvim/lazy/<name>` is at the locked commit,
   and **aborts with `RuntimeError` if it isn't**. Fix this with `:Lazy restore`
   (check out the lockfile) or `:Lazy update` (move the lockfile), never by
   editing the lock by hand.
2. Rewrites `plugin-defaults/<name>.md` from the paths listed in `SOURCES`.
   A directory entry includes every `*.lua` under it, recursively.
3. Rewrites the `-- Locked defaults:` headers of every file in `CONFIG_SOURCES`.

It is idempotent. A run with nothing changed produces no diff. Commit the
lockfile, the snapshots and the header changes **together** in the same
commit as the update (see `c473777 feat: add diffview and update plugins`).

Failure modes:

- `FileNotFoundError` on a plugin path: upstream moved or renamed its config
  file. Find the new location in the checkout and update that plugin's
  `SOURCES` entry.
- `FileNotFoundError` on a `lua/plugins/...` path: a spec file was renamed
  or moved without updating its `CONFIG_SOURCES` key.
- `KeyError` in the header loop: a `CONFIG_SOURCES` plugin is missing from
  `lazy-lock.json`. Install it first, or remove the entry.
- `CalledProcessError` from `git rev-parse`: the plugin is in the lockfile
  but not checked out, for example after `:Lazy clean` removed a disabled
  plugin. Reinstall it, or remove it from the lock and the script.
- The plugin root is hardcoded to `~/.local/share/nvim/lazy`. `NVIM_APPNAME`
  and `XDG_DATA_HOME` are not honoured.

The script never deletes snapshots. Remove stale `plugin-defaults/*.md`
files yourself.

## Adding, removing, moving and toggling plugins

**Add a plugin:**

1. Create `lua/plugins/<group>/<feature>.lua` following the spec shape above
   (`"owner/repo",` then `enabled = true,`).
2. Install it so the lockfile gets an entry. The user normally does this by
   opening Neovim. Headless: `nvim --headless "+Lazy! install" +qa`.
3. In `scripts/update-plugin-defaults.py`, add:
   - a `SOURCES` entry: lazy's plugin name (the repo basename, or `name =`) →
     the file(s) that define its defaults. Prefer the Lua config/defaults
     module, use `doc/<plugin>.txt` for Vimscript plugins, and use
     `README.md` only when nothing better exists.
   - a `CONFIG_SOURCES` entry: `"<group>/<feature>"` (no `.lua`) → list of
     the plugin names configured in that file.
   Pure dependencies with no user-facing config (plenary, nui,
   nvim-web-devicons, friendly-snippets, nvim-lspconfig, nvim-dap,
   spring-boot.nvim) are deliberately left out.
4. Run the script, check that the snapshot looks right, and commit spec +
   lock + snapshot + script change together.

**Remove a plugin:** delete the spec (or its block), delete its `SOURCES`
and `CONFIG_SOURCES` entries, delete `plugin-defaults/<name>.md`, and let
`:Lazy clean` drop it from the lockfile. Grep for leftover `require("<mod>")`,
`<Cmd>Plugin...`, and `plugin#func` references in `lua/` and `ftplugin/`.

**Move or rename a spec file:** update its `CONFIG_SOURCES` key, and fix the
relative `../../../` header path if the depth changes. Then rerun the script.

**Disable without removing:** flip `enabled = true` → `false`. The user
does this with `:PluginToggle`, and you can edit the line directly. Disabled
plugins stay in the lockfile and keep their snapshot. Currently disabled:
`llama.vim` and `vimtex`.

### `:PluginToggle` (`lua/config/plugin_toggle.lua`)

A floating list of every spec in `lua/plugins/`, grouped by directory.
`<Space>`/`<CR>` toggles, `w` writes, `q` quits. It warns when a toggle would
break something. To know what "uses" a plugin, it combines:

- `dependencies` from the specs, plus those lazy merges in from a plugin's
  own `lazy.lua`/rockspec. nvim-java pulls in nvim-dap and spring-boot.nvim
  this way, which is why they are in the lockfile with no spec of their own.
- A line scan of `init.lua`, `lua/`, `ftplugin/`, `after/` and `plugin/` for
  `require("mod")`, `prefix#func` autoload calls and `:Command` /
  `<cmd>Command` / `vim.cmd.Command` references. These are matched against
  the modules, autoload files and user commands found in each installed
  checkout (commands are found with `rg`). Comment lines are skipped.

Implications for code you write:

- Reference plugins in a way the scan can see (`require("x")`,
  `<cmd>Foo<cr>`, `vim.cmd("Foo")`) so the warnings stay accurate.
- The scan does not understand guards. `keymaps.lua` calls
  `llama#inst_cancel` and `:LlamaToggleAutoFim` behind existence checks, so
  `llama.vim` shows `✗ breaks keymaps.lua` while disabled. This is a known,
  harmless false positive. Use the same guard pattern for any global keymap
  that touches an optional plugin.

## Preview buffers (`lua/config/preview_buffers.lua`)

VS Code-style preview tabs. A file opened through navigation (`:edit`,
fzf-lua, neo-tree, go-to-definition, quickfix) becomes the single preview
buffer. Opening another file deletes it, unless it is modified or still shown
in a window, in which case it is pinned. Editing a buffer pins it, and so does
`<leader>bp`.

- State lives in `vim.b[buf].preview`: `true` = preview, `false` = pinned,
  `nil` = never classified (for example files passed on the command line,
  which count as permanent). `:bdelete` clears it.
- Classification happens on `BufAdd` only after `vim.v.vim_did_enter == 1`,
  and replacement is `vim.schedule`d from both `BufAdd` and `BufWinEnter`,
  because pickers and neo-tree show a buffer before listing it.
- Replacement is suspended while a **diffview** tab is current
  (`package.loaded["diffview.lib"]`), because diffview reuses its buffers.
- Public API: `require("config.preview_buffers").is_preview(buf)` and
  `.pin(buf)`. `bufferline.lua` uses `is_preview` for a `*` name suffix and
  an italic "preview" group sorted last. `neotree.lua`'s `open_visual` command
  pins every file opened together. If you add a picker or command that opens
  several files on purpose, pin them the same way.
- The trailing `*` exists because tmux with `screen-256color` drops italics.
  Don't remove it in favour of italics alone.
- Bufferline needs `name_formatter` **and** the `groups` entry. Bufferline
  escapes highlight codes returned from `name_formatter`, so the italics have
  to come from the group. `ungrouped` is redefined first on purpose so that
  previews sort last.

## Other non-obvious pieces

- **Neo-tree width memory** (`navigation/neotree.lua`): the width is stored
  per git root (or cwd outside a repo) in
  `stdpath("data")/neo-tree-width.json`. It is captured on `WinResized`,
  `WinLeave`, neo-tree close and `VimLeavePre`, and **merged** with the file
  on disk (only keys changed in this session), so parallel Neovim instances
  don't overwrite each other. Entries for directories that no longer exist
  are pruned. `window.width` is a function so the width is resolved on every
  open.
- **Colorscheme** (`appearance/onedark.lua`): onedark `darker`, recoloured
  to match opencode's TUI theme. onedark copies treesitter groups into LSP
  semantic-token groups at load time, so every override in `syntax` that
  should also apply in LSP-attached buffers needs a matching `lsp_to_syntax`
  entry. The commented-out catppuccin block at the top is kept on purpose.
- **Highlight overrides** belong in onedark's `highlights` table or in a
  `ColorScheme` autocmd, never as bare `nvim_set_hl` calls in
  `lua/config/*`. Config modules run before lazy loads onedark, and its
  `load()` runs `hi clear`, which silently drops them.
- **Treesitter** uses the nvim-treesitter **`main` branch** (the rewrite).
  Highlighting is not set up by the plugin: `config/autocmds.lua` calls
  `vim.treesitter.start` for a hard-coded filetype list, and `ftplugin/norg.lua`
  does the same for norg. To add a language, add its filetype to that list
  **and** install the parser with `:TSInstall <lang>`. Parsers are never
  installed automatically, so startup stays offline. Don't add
  `ensure_installed`/`highlight = { enable = true }` master-branch options.
  The main branch ignores them.
- **LSP** is split across several places:
  - `config/lsp.lua` uses the native `vim.lsp.config`/`vim.lsp.enable`
    API (solargraph runs through `bundle exec`).
  - `mason-lspconfig` v2 auto-enables every Mason-installed server except
    the ones in `automatic_enable.exclude`. Both Kotlin servers are excluded
    on purpose: fwcd's crashes on JDK 25/26, and kotlin.nvim drives
    `kotlin-lsp` itself.
  - `nvim-java` enables `jdtls`, and `rustaceanvim` manages rust-analyzer.
    Don't also enable these servers through lspconfig.
- **Kotlin LSP is installed by hand** from the VS Code Marketplace VSIX into
  `~/.local/share/kotlin-lsp` (`KOTLIN_LSP_DIR`). The EAP builds expire. The
  error "This build of kotlin-server has expired" means it needs a reinstall,
  not that the config is broken. The steps, the installed version and the
  Mason alternative are in the comment in `language/kotlin.lua`. Update the
  "Installed" line there when the server is upgraded.
  `jdk_for_symbol_resolution` is pinned to `/usr/lib/jvm/java-25-openjdk` to
  match the project's Gradle toolchain.
- **Machine-specific paths** that are expected to exist:
  `~/.venv/bin/python3` (`python3_host_prog`), `google-java-format` on `PATH`
  (Neoformat, `--aosp`), ImageMagick CLI (image.nvim `processor =
  "magick_cli"`, `build = false` to skip the luarock), a llama.cpp server on
  `127.0.0.1:8012` (llama.vim, disabled), `zathura` and `~/.texfiles/`
  (vimtex, disabled). Don't "fix" these into portable forms unless asked.
- **Clipboard:** `clipboard=unnamedplus`, so ordinary yanks go to the
  system clipboard. `<leader>y`/`<leader>p`/`<leader>P` use register `a` as
  a private clipboard. In visual mode `<leader>p` is instead "replace
  without yanking" (`"_dP`).
- `ftplugin/norg.lua` is left over from an earlier Neorg setup (there is no
  Neorg spec now). It is harmless, so leave it unless asked.

## Keymaps: what's taken

Check for collisions before adding a mapping. Global ones are in
`lua/config/keymaps.lua`. Plugin ones are in each spec's `keys` (search with
`rg -n '"<leader>' lua/`). Leader is `<Space>`, local leader is `\`.

| Prefix / key | Used for |
|---|---|
| `<leader>b*` | buffers: `bd` delete (mini.bufremove), `bp` pin preview, `br`/`bl`/`bo`/`bc` close (bufferline), `bb` neo-tree reveal |
| `<leader>s*` | search: `sf`/`sF`/`sg`/`sk` fzf-lua, `sr` spectre |
| `<leader>r*` | `rw`/`rf` spectre, `rn` rename tag or LSP symbol |
| `<leader>g*` | git: `gd` diffview toggle, `gh`/`gH` file/repo history |
| `<leader>c*` | `ca` code action, `cd` line diagnostics |
| `<leader>m`, `<leader>ms` | markview toggle / split (`<leader>m` waits for `timeoutlen`) |
| `<leader>llt` | llama auto-FIM toggle |
| other leaders | `e` neo-tree, `u` undotree, `k` hover, `f` substitute word, `x` chmod +x, `y`/`p`/`P` private register, `zig` LspRestart, `<leader><leader>` Neoformat |
| non-leader overrides | `K` splits the line (**not** hover), `Q` replays the last recorded macro (**not** multicursor, except in a non-linewise visual selection), `s`/`S` flash (replace substitute), `gd`/`gr` LSP, `<S-h>`/`<S-l>` buffer cycle, `<C-hjkl>` windows, `<A-j>`/`<A-k>` and visual `J`/`K` move lines, `<Esc>` clears search and cancels llama |

Give every new mapping a `desc`.

## Verifying changes

Run checks from outside the repo (for example the scratch directory) so
the cwd doesn't affect them. All of these load the user's real config and
installed plugins.

```sh
# Lua syntax for every tracked file
cd ~/.config/nvim && for f in $(git ls-files '*.lua'); do luajit -b "$f" /dev/null || echo "FAIL $f"; done

# Startup: errors show up in the output. "image.nvim: cannot query terminal
# size" is expected in headless mode and harmless.
nvim --headless -c 'lua for _,m in ipairs(vim.split(vim.fn.execute("messages"),"\n")) do if m~="" then print(m) end end' -c 'qa!'

# :PluginToggle smoke test: prints the list, including ? / ✗ / ⚠ markers
nvim --headless -c PluginToggle -c 'lua print(table.concat(vim.api.nvim_buf_get_lines(0,0,-1,false),"\n"))' -c 'qa!'

# Snapshot script: should leave no diff unless the lockfile changed
python3 scripts/update-plugin-defaults.py && git status --short
```

For behaviour that needs a real UI (bufferline rendering, preview-buffer
replacement, neo-tree width), say what you could not verify and ask the user
to check it in their editor. Don't claim it works.

Don't run `:Lazy update`/`:Lazy sync` (headless or not) unless asked. It
changes the user's installed plugins and the lockfile for every plugin.

## Commits

Conventional-commit style, lowercase, imperative: `feat: ...`,
`feat(neo-tree): ...`, `fix: ...`, `chore: ...`. Older history uses
capitalised `Feat:`/`Fix:`; don't copy that. Keep related changes in one
commit: spec + lockfile + `plugin-defaults/` + script + README together.
Commit only when asked. The repo works on `master` directly.
