# blink_preview.nvim

Preview and compare the different ways [blink.cmp](https://github.com/saghen/blink.cmp) popup windows can look, without editing your config.

`:BlinkPreview` opens a scratch tab with sample Lua code and shows **real** blink.cmp completion, documentation, and signature-help popup windows. Cycle through curated presets or tweak one option at a time until you find a look you like, then yank the equivalent blink.cmp config snippet.

## Requirements

- Neovim 0.10+ (tested on 0.12.6)
- [saghen/blink.cmp](https://github.com/saghen/blink.cmp) 1.x (tested on 1.10.2)

`blink_preview.nvim` drives blink.cmp's own window and renderer modules, so the preview is pixel-identical to real completions. Because of that it relies on blink.cmp internals and may need updates for future major versions.

## Installation

With `lazy.nvim`:

```lua
{
  'nobleach/blink_preview.nvim',
  cmd = 'BlinkPreview',
  keys = {
    { '<leader>bp', '<cmd>BlinkPreview<cr>', desc = 'Preview blink.cmp popups' },
  },
  opts = {},
}
```

For a manual install, clone the repository into a directory on your `runtimepath`:

```sh
git clone https://github.com/nobleach/blink_preview.nvim.git \
  ~/.local/share/nvim/site/pack/plugins/start/blink_preview.nvim
```

No dependency on `blink.cmp` is required in the spec: if blink.cmp is lazy-loaded and not loaded yet, the plugin asks lazy.nvim to load it (so your blink.cmp `opts` are applied) before opening the preview. With other plugin managers, make sure blink.cmp is set up before opening the preview.

## Usage

Run `:BlinkPreview` to open the preview tab. Press `q` or `<Esc>` to close it and restore your blink.cmp state exactly as it was.

The preview starts on the **Current setup** preset, generated from your live blink.cmp configuration. Use `<Tab>` / `<S-Tab>` to move through presets, or press a number key `1`–`9` to jump directly to one.

### Presets

| # | Preset | What it shows |
|---|--------|---------------|
| 1 | Current setup | Your live blink.cmp configuration |
| 2 | Classic Rounded | Rounded borders, docs to the right, default columns |
| 3 | Single · Docs West | Single-line borders, docs on the left |
| 4 | Double · Compact | Double borders, shorter menu, scrollbar visible, docs right |
| 5 | No Border · Blended | Borderless, 20% transparent windows with scrollbar gutter |
| 6 | Minimal · Menu Only | Label-only menu, no documentation window |
| 7 | Padded · Signature Help | Padded windows with the signature help popup above the menu |
| 8 | Shadow · Detailed | Shadow borders, docs on the left, source names shown |
| 9 | Unicode Box · All Columns | Box-drawing border with kind and source columns |

### Individual options

Pressing an option key edits the current style; the header marks it as `customized`. Jumping to any preset (including the current one) resets the individual edits.

| Key | Cycles / toggles |
|-----|------------------|
| `b` | Menu border: rounded, single, double, solid, shadow, padded, none, auto (`vim.o.winborder`), unicode box |
| `B` | Docs + signature border (same list) |
| `d` | Menu direction: south first, north first |
| `D` | Docs side: east, west, north, south |
| `l` | Menu layout: default, nvim-cmp, kind-first, label-only, detailed, all |
| `m` | Menu max height: 6, 8, 10, 12, 15 |
| `w` | Winblend for all windows: 0, 10, 20, 30 |
| `x` | Toggle scrollbar |
| `s` | Toggle documentation window |
| `S` | Toggle signature help window |
| `j` / `k` | Select next / previous completion item (updates the docs window) |
| `c` | Toggle a floating viewer with the equivalent blink.cmp config |
| `y` | Yank the equivalent config to the clipboard and `"` register |
| `q` / `<Esc>` | Close the preview and restore blink.cmp |

### Getting the config

Press `c` to view the generated snippet in a floating window, or `y` to copy it straight to the clipboard. The snippet is a valid Lua fragment for blink.cmp's `opts`:

```lua
completion = {
  menu = {
    border = 'rounded',
    winblend = 0,
    scrollbar = true,
    max_height = 10,
    direction_priority = { 's', 'n' },
    draw = {
      align_to = 'label',
      columns = {
        { 'kind_icon' },
        { 'label', 'label_description', gap = 1 },
      },
    },
  },
  documentation = {
    window = {
      border = 'rounded',
      winblend = 0,
      scrollbar = true,
      direction_priority = {
        menu_north = { 'e', 'w', 'n', 's' },
        menu_south = { 'e', 'w', 's', 'n' },
      },
    },
  },
},
signature = {
  window = {
    border = 'rounded',
    winblend = 0,
    scrollbar = true,
  },
},
```

The docs and signature window styles are always included, even if you used `s` or `S` to hide those popups in the preview: those two keys are preview-only toggles, and `signature.enabled` is a feature toggle rather than an appearance option. In the float, `y` yanks and `c` / `<Esc>` / `q` closes it.

### Commands

| Command | Description |
|---------|-------------|
| `:BlinkPreview` | Toggle the preview |
| `:BlinkPreview open` | Open the preview |
| `:BlinkPreview close` | Close the preview |
| `:BlinkPreview next` / `prev` | Cycle presets while open |
| `:BlinkPreview 3` | Jump to a preset number while open |
| `:BlinkPreview config` | Toggle the config viewer |
| `:BlinkPreview yank` | Yank the config snippet |

## Configuration

`setup()` is optional. Pass `keymaps` to change an action's key(s) or disable it with `false`:

```lua
require('blink_preview').setup({
  keymaps = {
    menu_border = false, -- disable `b`
    next_preset = ']p',
    prev_preset = '[p',
    quit = { 'q', '<Esc>', '<C-c>' },
  },
})
```

Available keymap actions: `next_preset`, `prev_preset`, `menu_border`, `doc_border`, `menu_direction`, `doc_side`, `layout`, `max_height`, `winblend`, `scrollbar`, `docs`, `signature`, `select_next`, `select_prev`, `config`, `yank`, `quit`.

## Notes

- The preview positions the sample code so the preferred docs side has room; blink.cmp still falls back to another side when the terminal is genuinely too small. The preview uses modest docs `desired_min_width` / `desired_min_height` values for this reason, and does not emit those overrides in the snippet.
- If your current `completion.menu.draw.columns` is custom (or a function) and does not match a known layout, the **Current setup** preset shows it with layout `custom`; cycling `l` switches to the built-in layouts.
- `:BlinkPreview` opens a scratch tab, so it works from any buffer without touching your current file.

## Tests

Headless integration tests use your installed blink.cmp:

```sh
make test
# or, with a custom blink.cmp checkout:
BLINK_CMP_PATH=/path/to/blink.cmp nvim --headless -u NONE \
  --cmd 'set lines=45 columns=150' -c 'luafile tests/run.lua'
```

The default blink.cmp path is `~/.local/share/nvim/lazy/blink.cmp`.
