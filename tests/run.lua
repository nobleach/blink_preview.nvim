-- Headless test suite for blink_preview.nvim.
-- Run with: nvim --headless -u NONE --cmd 'set lines=45 columns=150' -c 'luafile tests/run.lua'
-- Optional: set BLINK_CMP_PATH to the blink.cmp checkout if it is not in the default lazy.nvim path.

local function script_root()
  local source = debug.getinfo(1, 'S').source:sub(2)
  return vim.fn.fnamemodify(source, ':p:h:h')
end

local root = script_root()
vim.opt.rtp:prepend(root)

local blink_path = os.getenv('BLINK_CMP_PATH') or vim.fn.expand('~/.local/share/nvim/lazy/blink.cmp')
if not vim.uv.fs_stat(blink_path) then
  io.stderr:write('blink.cmp not found at ' .. blink_path .. ' (set BLINK_CMP_PATH)\n')
  vim.cmd('cq 1')
end
vim.opt.rtp:prepend(blink_path)

local api = vim.api

local tests = {}
local function test(name, fn)
  tests[#tests + 1] = { name = name, fn = fn }
end

local function fail(message)
  error(message, 2)
end

local function ok(condition, message)
  if not condition then
    fail(message or 'assertion failed')
  end
end

local function eq(actual, expected, message)
  if not vim.deep_equal(actual, expected) then
    fail(
      (message or 'values differ')
        .. '\nexpected: '
        .. vim.inspect(expected)
        .. '\nactual:   '
        .. vim.inspect(actual)
    )
  end
end

local function press(keys)
  api.nvim_feedkeys(api.nvim_replace_termcodes(keys, true, false, true), 'x', false)
end

local styles = require('blink_preview.styles')
local samples = require('blink_preview.samples')
local preview = require('blink_preview')
local bridge = require('blink_preview.bridge')

-------------------------------------------------------------------------------
-- Unit tests
-------------------------------------------------------------------------------

test('resolve_border follows winborder for auto and expands unicode/custom', function()
  local old = vim.o.winborder
  vim.o.winborder = ''
  eq(styles.resolve_border('auto', 'none'), 'none')
  eq(styles.resolve_border('auto', 'padded'), 'padded')
  vim.o.winborder = 'single'
  eq(styles.resolve_border('auto', 'none'), 'single')
  vim.o.winborder = old

  eq(styles.resolve_border('rounded', 'none'), 'rounded')
  local unicode = styles.resolve_border('unicode', 'none')
  eq(#unicode, 8)
  eq(unicode, styles.unicode_border)
  local custom = { 'a', 'b' }
  eq(styles.resolve_border(custom, 'none'), custom)

  ok(styles.border_label('auto', 'none'):find('auto', 1, true))
  eq(styles.border_label('unicode', 'none'), 'unicode box')
  eq(styles.border_label(custom, 'none'), 'custom box')
end)

test('docs priority ordering and reverse mapping', function()
  local auto = { menu_north = { 'e', 'w', 'n', 's' }, menu_south = { 'e', 'w', 's', 'n' } }
  eq(styles.doc_priority({ doc_side = 'auto' }), auto)
  eq(styles.doc_priority({ doc_side = 'w' }), {
    menu_north = { 'w', 'e', 'n', 's' },
    menu_south = { 'w', 'e', 's', 'n' },
  })
  eq(styles.doc_priority({ doc_side = 'n' }), {
    menu_north = { 'n', 'e', 'w', 's' },
    menu_south = { 'n', 'e', 'w', 's' },
  })
  eq(styles.doc_priority({ doc_side = 's' }), {
    menu_north = { 's', 'e', 'w', 'n' },
    menu_south = { 's', 'e', 'w', 'n' },
  })

  -- blink.cmp's default priority is east-first, so it maps to side 'e'.
  eq(styles.doc_side_from_priority(auto), 'e')
  eq(styles.doc_side_from_priority(styles.doc_priority({ doc_side = 'e' })), 'e')
  eq(styles.doc_side_from_priority(styles.doc_priority({ doc_side = 'w' })), 'w')
  eq(styles.doc_side_from_priority(styles.doc_priority({ doc_side = 's' })), 's')
  local custom = { menu_north = { 'n', 's', 'e', 'w' }, menu_south = { 'n', 's', 'e', 'w' } }
  eq(styles.doc_side_from_priority(custom), 'custom')
  local custom_priority = styles.doc_priority({ doc_side = 'custom', doc_priority = custom })
  eq(custom_priority, custom)
end)

test('option cycle helpers wrap and handle unknown/custom values', function()
  eq(styles.next_border('rounded'), 'single')
  eq(styles.next_border('unicode'), 'rounded')
  eq(styles.next_border({ 'custom' }), 'rounded')
  eq(styles.next_border('rounded', -1), 'unicode')

  eq(styles.next_direction({ 's', 'n' }), { 'n', 's' })
  eq(styles.next_direction({ 'n', 's' }), { 's', 'n' })

  eq(styles.next_doc_side('e'), 'w')
  eq(styles.next_doc_side('s'), 'e')
  eq(styles.next_doc_side('custom'), 'e')

  eq(styles.next_winblend(0), 10)
  eq(styles.next_winblend(30), 0)
  eq(styles.next_max_height(10), 12)
  eq(styles.next_max_height(15), 6)

  eq(styles.next_layout('all'), 'default')
  eq(styles.next_layout('custom'), 'default')
  eq(styles.next_layout('custom', -1), 'all')
end)

test('snapshot from live config and presets', function()
  local info = {
    menu_cfg = { winblend = 0, max_height = 10 },
    docs_window_cfg = {},
    signature_enabled = true,
    docs_enabled = true,
    menu_win_border = 'rounded',
    docs_win_border = 'single',
    menu_win_scrollbar = true,
    menu_columns = styles.layout_columns('nvim-cmp'),
    menu_direction = { 's', 'n' },
    docs_priority = styles.doc_priority({ doc_side = 'auto' }),
    menu_align_to = 'label',
  }
  local snapshot = styles.snapshot_from_live(info)
  eq(snapshot.menu_border, 'rounded')
  eq(snapshot.doc_border, 'single')
  eq(snapshot.layout, 'nvim-cmp')
  eq(snapshot.doc_side, 'e')
  eq(snapshot.signature, true)
  eq(snapshot.docs, true)
  eq(snapshot.columns, styles.layout_columns('nvim-cmp'))

  local presets = styles.build_presets(snapshot)
  eq(#presets, #styles.presets)
  eq(presets[1].name, 'Current setup')
  eq(presets[1].style.layout, 'nvim-cmp')
  for _, preset in ipairs(presets) do
    ok(preset.name and preset.description)
    ok(type(preset.style.columns) == 'table', preset.name .. ' has columns')
    ok(type(preset.style.align_to) == 'string', preset.name .. ' has align_to')
    ok(type(preset.style.menu_direction) == 'table', preset.name .. ' has direction')
  end
end)

test('snippet is valid Lua and reflects the style', function()
  local snapshot = styles.snapshot_from_live({
    menu_cfg = { winblend = 0, max_height = 10 },
    docs_window_cfg = {},
    signature_enabled = false,
    docs_enabled = true,
    menu_win_border = 'rounded',
    docs_win_border = 'rounded',
    menu_win_scrollbar = true,
    menu_columns = styles.layout_columns('default'),
    menu_direction = { 's', 'n' },
    docs_priority = styles.doc_priority({ doc_side = 'auto' }),
    menu_align_to = 'label',
  })

  local function parse(snippet)
    local chunk, err = load('return {\n' .. snippet .. '\n}', 'blink_preview_snippet', 't', {})
    ok(chunk, 'snippet is invalid Lua: ' .. tostring(err) .. '\n' .. snippet)
    return chunk()
  end

  local classic = styles.preset_style(styles.presets[2], snapshot)
  local snippet = styles.snippet(classic, { preset_name = 'Classic Rounded' })
  local opts = parse(snippet)
  eq(opts.completion.menu.border, 'rounded')
  eq(opts.completion.menu.winblend, 0)
  eq(opts.completion.menu.scrollbar, true)
  eq(opts.completion.menu.max_height, 10)
  eq(opts.completion.menu.direction_priority, { 's', 'n' })
  eq(opts.completion.menu.draw.align_to, 'label')
  eq(opts.completion.menu.draw.columns, styles.layout_columns('default'))
  eq(opts.completion.documentation.window.border, 'rounded')
  eq(opts.completion.documentation.window.direction_priority, styles.doc_priority({ doc_side = 'auto' }))
  eq(opts.signature.window.border, 'rounded')
  ok(snippet:find('Preview-only: docs on, signature off', 1, true))

  local west = styles.preset_style(styles.presets[3], snapshot)
  local west_opts = parse(styles.snippet(west, { preset_name = 'Single · Docs West' }))
  eq(west_opts.completion.menu.border, 'single')
  eq(
    west_opts.completion.documentation.window.direction_priority,
    styles.doc_priority({ doc_side = 'w' })
  )

  local all_columns = styles.preset_style(styles.presets[9], snapshot)
  local all_opts = parse(styles.snippet(all_columns, { preset_name = 'Unicode · All' }))
  eq(all_opts.completion.menu.border, styles.unicode_border)
  eq(all_opts.completion.menu.draw.columns, styles.layout_columns('all'))

  -- Auto border becomes a commented line, i.e. nil when parsed.
  local old = vim.o.winborder
  vim.o.winborder = 'single'
  local auto_style = vim.deepcopy(classic)
  auto_style.menu_border = 'auto'
  auto_style.doc_border = 'auto'
  local auto_snippet = styles.snippet(auto_style, { preset_name = 'Auto' })
  ok(auto_snippet:find("winborder (currently 'single')", 1, true))
  local auto_opts = parse(auto_snippet)
  eq(auto_opts.completion.menu.border, nil)
  eq(auto_opts.completion.documentation.window.border, nil)
  vim.o.winborder = old
end)

-------------------------------------------------------------------------------
-- Integration tests with real blink.cmp
-------------------------------------------------------------------------------

local cmp = require('blink.cmp')
cmp.setup({
  keymap = { preset = 'none' },
  appearance = { nerd_font_variant = 'mono' },
  completion = {
    menu = {
      border = 'rounded',
      winblend = 0,
      draw = {
        columns = {
          { 'label', 'label_description', gap = 1 },
          { 'kind_icon', 'kind', gap = 1 },
        },
      },
    },
    documentation = {
      auto_show = true,
      auto_show_delay_ms = 100,
      window = { border = 'rounded', winblend = 0 },
    },
  },
  signature = { enabled = true, window = { border = 'rounded', show_documentation = false } },
  sources = { default = {} },
})

local config = require('blink.cmp.config')
local menu_mod = require('blink.cmp.completion.windows.menu')
local docs_mod = require('blink.cmp.completion.windows.documentation')
local sig_mod = require('blink.cmp.signature.window')
local context_mod = require('blink.cmp.completion.trigger.context')

local menu_cfg_ref = config.completion.menu
local docs_window_ref = config.completion.documentation.window
local sig_window_ref = config.signature.window

local orig = {
  menu_cfg = vim.deepcopy(config.completion.menu),
  docs_window = vim.deepcopy(config.completion.documentation.window),
  sig_window = vim.deepcopy(config.signature.window),
  menu_win_cfg = vim.deepcopy(menu_mod.win.config),
  docs_win_cfg = vim.deepcopy(docs_mod.win.config),
  sig_win_cfg = vim.deepcopy(sig_mod.win.config),
}

local function assert_restored(check_renderer, check_runtime)
  if check_renderer == nil then
    check_renderer = true
  end
  eq(config.completion.menu, orig.menu_cfg, 'menu config restored')
  eq(config.completion.documentation.window, orig.docs_window, 'docs window config restored')
  eq(config.signature.window, orig.sig_window, 'signature window config restored')
  eq(menu_mod.win.config, orig.menu_win_cfg, 'menu window config restored')
  eq(docs_mod.win.config, orig.docs_win_cfg, 'docs window config restored')
  eq(sig_mod.win.config, orig.sig_win_cfg, 'signature window config restored')
  ok(rawequal(config.completion.menu, menu_cfg_ref), 'menu config table identity kept')
  ok(rawequal(config.completion.documentation.window, docs_window_ref), 'docs window table identity kept')
  ok(rawequal(config.signature.window, sig_window_ref), 'signature window table identity kept')
  if check_renderer then
    ok(menu_mod.renderer == nil, 'menu renderer reset')
  end
  ok(menu_mod.win.scrollbar ~= nil, 'menu scrollbar object rebuilt')
  ok(not menu_mod.win:is_open(), 'menu closed')
  ok(not docs_mod.win:is_open(), 'docs closed')
  ok(not sig_mod.win:is_open(), 'signature closed')
  if check_runtime ~= false then
    ok(menu_mod.context == nil, 'menu context reset')
    ok(docs_mod.shown_item == nil, 'docs item reset')
    ok(sig_mod.context == nil, 'signature context reset')
  end
end

local function docs_side_of(w)
  local doc_cfg = api.nvim_win_get_config(w.docs)
  if doc_cfg.relative == 'win' then
    if doc_cfg.col > 5 then
      return 'e'
    elseif doc_cfg.col < -5 then
      return 'w'
    end
    return doc_cfg.row < 0 and 'n' or 's'
  end
  local mp = api.nvim_win_get_position(w.menu)
  local dp = api.nvim_win_get_position(w.docs)
  if dp[1] + 2 < mp[1] then
    return 'n'
  elseif dp[1] > mp[1] + api.nvim_win_get_height(w.menu) + 2 then
    return 's'
  end
  return dp[2] > mp[2] and 'e' or 'w'
end

local function menu_window_for_preset(i)
  preview.jump_preset(i)
  return preview.status(), bridge.windows()
end

test('open shows real blink.cmp windows from the current config', function()
  preview.setup({})
  local tabs_before = vim.fn.tabpagenr('$')
  preview.open()

  ok(preview.is_open())
  eq(vim.fn.tabpagenr('$'), tabs_before + 1)
  eq(vim.bo.filetype, 'blink-preview')

  local status = preview.status()
  eq(status.preset_idx, 1)
  eq(status.preset_name, 'Current setup')
  eq(status.modified, false)
  eq(status.style.menu_border, 'rounded')
  eq(status.style.layout, 'nvim-cmp')
  eq(status.style.doc_side, 'e')
  eq(status.style.docs, true)
  eq(status.style.signature, true)
  eq(status.style.scrollbar, true)
  eq(status.style.winblend, 0)
  eq(status.style.menu_max_height, 10)

  local w = bridge.windows()
  ok(w.menu and w.docs and w.signature, 'menu, docs, and signature windows open')
  eq(menu_mod.win.config.border, 'rounded')
  eq(docs_mod.win.config.border, 'rounded')
  eq(menu_mod.win.config.max_height, 10)
  eq(menu_mod.win.config.winblend, 0)
  eq(config.completion.menu.direction_priority, { 's', 'n' })
  eq(config.completion.documentation.window.direction_priority, styles.doc_priority({ doc_side = 'e' }))

  local items = bridge.items()
  eq(#items, 8)
  eq(menu_mod.win:get_buf(), api.nvim_win_get_buf(w.menu))
  local menu_lines = api.nvim_buf_get_lines(menu_mod.win:get_buf(), 0, -1, false)
  eq(#menu_lines, 8)
  ok(menu_lines[1]:find('read_file', 1, true))
  ok(menu_lines[4]:find('require~', 1, true))
  local docs_lines = api.nvim_buf_get_lines(docs_mod.win:get_buf(), 0, -1, false)
  eq(docs_lines[1], 'io.read_file(path, opts)')

  local stage_lines = api.nvim_buf_get_lines(0, 0, 12, false)
  ok(stage_lines[1]:find('blink_preview.nvim', 1, true))
  ok(stage_lines[1]:find('Current setup', 1, true))
  ok(stage_lines[7]:find('selected 1/8', 1, true))
  ok(stage_lines[7]:find('read_file', 1, true))

  eq(docs_side_of(w), 'e', 'auto docs placement is east on a wide terminal')

  -- Opening again focuses the existing preview tab instead of creating another.
  preview.open()
  eq(vim.fn.tabpagenr('$'), tabs_before + 1)

  preview.close()
  eq(vim.fn.tabpagenr('$'), tabs_before)
  ok(not preview.is_open())
  assert_restored()
  eq(menu_mod.auto_show.enabled({}, {}), true, 'auto_show restored')
end)

test('all curated presets apply their window settings', function()
  preview.setup({})
  preview.open()

  -- Classic Rounded
  local status, w = menu_window_for_preset(2)
  eq(status.style.menu_border, 'rounded')
  eq(status.style.doc_border, 'rounded')
  eq(status.style.layout, 'default')
  eq(status.modified, false)
  eq(menu_mod.win.config.border, 'rounded')
  eq(docs_mod.win.config.border, 'rounded')
  ok(w.menu and w.docs and not w.signature)
  eq(docs_side_of(w), 'e')

  -- Single · Docs West
  status, w = menu_window_for_preset(3)
  eq(status.style.menu_border, 'single')
  eq(status.style.doc_side, 'w')
  eq(menu_mod.win.config.border, 'single')
  eq(docs_mod.win.config.border, 'single')
  eq(docs_side_of(w), 'w', 'docs window on the left')

  -- Double · Compact
  status, w = menu_window_for_preset(4)
  eq(status.style.menu_border, 'double')
  eq(status.style.menu_max_height, 6)
  eq(menu_mod.win.config.max_height, 6)
  ok(api.nvim_win_get_height(w.menu) < 6, 'compact menu is shorter than max_height including border')
  ok(w.menu_win.scrollbar and w.menu_win.scrollbar:is_visible(), 'compact menu shows a scrollbar')
  eq(docs_side_of(w), 'e', 'docs window on the right')

  -- No Border · Blended
  status, w = menu_window_for_preset(5)
  eq(status.style.menu_border, 'none')
  eq(status.style.doc_border, 'none')
  eq(status.style.winblend, 20)
  eq(menu_mod.win.config.border, 'none')
  eq(docs_mod.win.config.border, 'none')
  eq(api.nvim_get_option_value('winblend', { win = w.menu }), 20)
  eq(api.nvim_get_option_value('winblend', { win = w.docs }), 20)
  ok(w.menu_win.scrollbar and w.menu_win.scrollbar.win.enable_gutter, 'borderless scrollbar uses a gutter')

  -- Minimal · Menu Only
  status, w = menu_window_for_preset(6)
  eq(status.style.docs, false)
  eq(status.style.layout, 'label-only')
  eq(status.style.menu_max_height, 8)
  ok(w.menu and w.docs == nil and w.signature == nil, 'docs and signature windows hidden')
  local minimal_lines = api.nvim_buf_get_lines(menu_mod.win:get_buf(), 0, -1, false)
  eq(#minimal_lines, 8)
  ok(not minimal_lines[1]:find('io', 1, true), 'label-only layout omits descriptions')

  -- Padded · Signature Help
  status, w = menu_window_for_preset(7)
  eq(status.style.signature, true)
  eq(status.style.menu_border, 'padded')
  eq(menu_mod.win.config.border, 'padded')
  eq(docs_mod.win.config.border, 'padded')
  eq(sig_mod.win.config.border, 'padded')
  ok(w.menu and w.docs and w.signature, 'signature window shown')
  local sig_lines = api.nvim_buf_get_lines(sig_mod.win:get_buf(), 0, -1, false)
  ok(table.concat(sig_lines, '\n'):find('read_file(', 1, true), 'signature buffer rendered')
  eq(docs_side_of(w), 'e')

  -- Shadow · Detailed
  status, w = menu_window_for_preset(8)
  eq(status.style.menu_border, 'shadow')
  eq(status.style.layout, 'detailed')
  eq(status.style.doc_side, 'w')
  eq(menu_mod.win.config.border, 'shadow')
  ok(w.menu and w.docs and not w.signature)
  local detailed_lines = api.nvim_buf_get_lines(menu_mod.win:get_buf(), 0, -1, false)
  ok(detailed_lines[1]:find('Lua', 1, true), 'detailed layout includes source name')
  eq(docs_side_of(w), 'w')

  -- Unicode Box · All Columns
  status, w = menu_window_for_preset(9)
  eq(status.style.menu_border, 'unicode')
  eq(status.style.layout, 'all')
  eq(menu_mod.win.config.border, styles.unicode_border)
  eq(docs_mod.win.config.border, styles.unicode_border)
  local all_lines = api.nvim_buf_get_lines(menu_mod.win:get_buf(), 0, -1, false)
  ok(all_lines[1]:find('Function', 1, true), 'all layout includes kind text')
  ok(all_lines[1]:find('Lua', 1, true), 'all layout includes source name')
  eq(docs_side_of(w), 'e')

  -- Preset navigation wraps.
  preview.jump_preset(9)
  preview.next_preset()
  eq(preview.status().preset_idx, 1)
  preview.prev_preset()
  eq(preview.status().preset_idx, 9)
  preview.jump_preset(2)
  eq(preview.status().preset_idx, 2)
  eq(preview.status().preset_name, 'Classic Rounded')

  preview.close()
  assert_restored()
end)

test('individual option keys cycle and re-render windows', function()
  preview.setup({})
  preview.open()
  preview.jump_preset(2)

  -- b: menu border
  press('b')
  eq(preview.status().style.menu_border, 'single')
  eq(preview.status().modified, true)
  eq(menu_mod.win.config.border, 'single')
  press('b')
  eq(preview.status().style.menu_border, 'double')
  eq(menu_mod.win.config.border, 'double')

  -- B: docs + signature border
  press('B')
  eq(preview.status().style.doc_border, 'single')
  eq(docs_mod.win.config.border, 'single')
  eq(sig_mod.win.config.border, 'single')

  -- Jumping to a preset clears customization.
  preview.jump_preset(2)
  eq(preview.status().modified, false)

  -- d: menu direction moves the menu from below to above the cursor.
  local before = api.nvim_win_get_position(bridge.windows().menu)
  press('d')
  eq(preview.status().style.menu_direction, { 'n', 's' })
  eq(config.completion.menu.direction_priority, { 'n', 's' })
  local after = api.nvim_win_get_position(bridge.windows().menu)
  ok(after[1] < before[1], 'north-first menu is placed above the cursor')

  -- D: docs side cycles e -> w -> n -> s -> e, and placement follows.
  for _, expected in ipairs({ 'w', 'n', 's', 'e' }) do
    press('D')
    eq(preview.status().style.doc_side, expected)
    local w = bridge.windows()
    ok(w.docs, 'docs window remains open for side ' .. expected)
    eq(docs_side_of(w), expected, 'docs placement matches side ' .. expected)
  end

  preview.jump_preset(2)

  -- l: layout
  press('l')
  eq(preview.status().style.layout, 'nvim-cmp')
  eq(preview.status().style.columns, styles.layout_columns('nvim-cmp'))
  local layout_lines = api.nvim_buf_get_lines(menu_mod.win:get_buf(), 0, -1, false)
  ok(layout_lines[1]:find('Function', 1, true), 'nvim-cmp layout renders kind text')

  -- m: menu max height
  press('m')
  eq(preview.status().style.menu_max_height, 12)
  eq(menu_mod.win.config.max_height, 12)

  -- w: winblend
  press('w')
  eq(preview.status().style.winblend, 10)
  eq(menu_mod.win.config.winblend, 10)
  eq(docs_mod.win.config.winblend, 10)
  eq(api.nvim_get_option_value('winblend', { win = bridge.windows().menu }), 10)

  -- x: scrollbar
  press('x')
  eq(preview.status().style.scrollbar, false)
  eq(menu_mod.win.config.scrollbar, false)
  ok(bridge.windows().menu_win.scrollbar == nil, 'menu scrollbar removed')
  press('x')
  eq(preview.status().style.scrollbar, true)
  ok(bridge.windows().menu_win.scrollbar ~= nil, 'menu scrollbar recreated')

  -- s: docs window toggle
  press('s')
  eq(preview.status().style.docs, false)
  ok(bridge.windows().docs == nil, 'docs window closed')
  press('s')
  eq(preview.status().style.docs, true)
  ok(bridge.windows().docs, 'docs window reopened')

  -- S: signature window toggle
  press('S')
  eq(preview.status().style.signature, true)
  ok(bridge.windows().signature, 'signature window opened')
  press('S')
  eq(preview.status().style.signature, false)
  ok(bridge.windows().signature == nil, 'signature window closed')

  -- j / k: select items and refresh documentation
  preview.jump_preset(2)
  press('j')
  eq(preview.status().selected_idx, 2)
  eq(api.nvim_win_get_cursor(bridge.windows().menu)[1], 2)
  local docs_lines = api.nvim_buf_get_lines(docs_mod.win:get_buf(), 0, -1, false)
  eq(docs_lines[1], 'blink_preview.render(opts)')
  press('k')
  eq(preview.status().selected_idx, 1)
  press('k')
  eq(preview.status().selected_idx, 8)
  docs_lines = api.nvim_buf_get_lines(docs_mod.win:get_buf(), 0, -1, false)
  ok(table.concat(docs_lines, '\n'):find('Returns from the current function', 1, true))
  press('j')
  eq(preview.status().selected_idx, 1)

  preview.close()
  assert_restored()
end)

test('auto border, unicode border, yank, and config float', function()
  preview.setup({})
  preview.open()

  local old_winborder = vim.o.winborder
  vim.o.winborder = 'single'
  preview.jump_preset(5)
  local guard = 0
  while preview.status().style.menu_border ~= 'auto' and guard < 20 do
    press('b')
    guard = guard + 1
  end
  eq(preview.status().style.menu_border, 'auto')
  eq(menu_mod.win.config.border, 'single')
  guard = 0
  while preview.status().style.doc_border ~= 'auto' and guard < 20 do
    press('B')
    guard = guard + 1
  end
  eq(preview.status().style.doc_border, 'auto')
  eq(docs_mod.win.config.border, 'single')
  local auto_snippet = preview.snippet()
  ok(auto_snippet:find("winborder (currently 'single')", 1, true))
  local auto_opts = assert(load('return {\n' .. auto_snippet .. '\n}', 'auto_snippet', 't', {}))()
  eq(auto_opts.completion.menu.border, nil)
  eq(auto_opts.completion.documentation.window.border, nil)
  vim.o.winborder = old_winborder

  preview.jump_preset(9)
  preview.jump_preset(2)

  -- y yanks the current snippet to the unnamed register.
  press('y')
  eq(vim.fn.getreg('"'), preview.snippet())
  ok(vim.fn.getreg('"') == vim.fn.getreg('"'))

  -- c opens a floating config viewer with the snippet.
  press('c')
  ok(preview.is_config_open(), 'config float opened')
  local config_win
  for _, win in ipairs(api.nvim_list_wins()) do
    local win_cfg = api.nvim_win_get_config(win)
    if win_cfg.relative ~= '' then
      local text = table.concat(api.nvim_buf_get_lines(api.nvim_win_get_buf(win), 0, -1, false), '\n')
      if text:find('Generated by blink_preview.nvim', 1, true) then
        config_win = win
      end
    end
  end
  ok(config_win, 'config float window found')
  local cfg_lines = api.nvim_buf_get_lines(api.nvim_win_get_buf(config_win), 0, -1, false)
  local cfg_text = table.concat(cfg_lines, '\n')
  ok(cfg_text:find('completion = {', 1, true))
  ok(cfg_text:find("border = 'rounded'", 1, true))

  -- y inside the float also yanks.
  vim.fn.setreg('"', '')
  press('y')
  eq(vim.fn.getreg('"'), preview.snippet())

  -- c closes the float but keeps the preview open.
  press('c')
  ok(not preview.is_config_open(), 'config float closed')
  ok(preview.is_open(), 'preview still open after closing float')
  eq(vim.bo.filetype, 'blink-preview')

  -- q in the float closes only the float.
  press('c')
  ok(preview.is_config_open())
  press('q')
  ok(not preview.is_config_open())
  ok(preview.is_open())

  -- q in the stage closes the preview.
  press('q')
  ok(not preview.is_open())
  assert_restored()
end)

test('keymap configuration can replace or disable bindings', function()
  preview.setup({ keymaps = { menu_border = false, next_preset = ']p' } })
  preview.open()
  local buf = api.nvim_get_current_buf()
  local maps = {}
  for _, map in ipairs(api.nvim_buf_get_keymap(buf, 'n')) do
    maps[map.lhs] = map
  end
  ok(maps['b'] == nil, 'disabled menu_border key is not mapped')
  ok(maps[']p'] ~= nil, 'custom next_preset key is mapped')
  ok(maps['<Tab>'] == nil, 'replaced next_preset key is not mapped')
  press(']p')
  eq(preview.status().preset_idx, 2)
  preview.close()
  assert_restored()

  -- Reset to defaults for any later tests.
  preview.setup({})
end)

test('close restores blink.cmp so real completion windows work again', function()
  preview.setup({})
  preview.open()
  preview.jump_preset(9)
  preview.next_preset()
  press('d')
  press('w')
  preview.close()
  assert_restored()

  -- Use blink.cmp's real menu/docs functions with sample items after closing.
  local buf = api.nvim_create_buf(false, true)
  api.nvim_set_current_buf(buf)
  api.nvim_buf_set_lines(buf, 0, -1, false, { 'local x = re' })
  vim.wo.virtualedit = 'onemore'
  api.nvim_win_set_cursor(0, { 1, #'local x = re' })

  local ctx = samples.make_context(context_mod)
  menu_mod.open_with_items(ctx, samples.items())
  menu_mod.open()
  menu_mod.update_position()
  ok(menu_mod.win:is_open(), 'real menu opens after preview close')
  eq(menu_mod.win.config.border, orig.menu_win_cfg.border)
  eq(menu_mod.win.config.max_height, orig.menu_win_cfg.max_height)
  ok(menu_mod.renderer ~= nil, 'real renderer created on next open')
  local lines = api.nvim_buf_get_lines(menu_mod.win:get_buf(), 0, -1, false)
  ok(lines[1]:find('read_file', 1, true))

  docs_mod.show_item(ctx, samples.items()[1])
  ok(docs_mod.win:is_open(), 'real docs window opens after preview close')
  eq(docs_mod.win.config.border, orig.docs_win_cfg.border)
  docs_mod.close()
  menu_mod.close()
  -- Real blink.cmp keeps its renderer and context around between opens; only config/window state must match.
  assert_restored(false, false)
  api.nvim_buf_delete(buf, { force = true })
end)

test('closing the preview tab externally cleans up and restores state', function()
  preview.setup({})
  preview.open()
  ok(preview.is_open())
  eq(vim.fn.tabpagenr('$'), 2)
  vim.cmd('tabclose')
  vim.wait(500, function()
    return not preview.is_open()
  end)
  ok(not preview.is_open(), 'preview closed itself after its tab was closed')
  eq(vim.fn.tabpagenr('$'), 1)
  assert_restored()
end)

test('VimResized re-renders without losing windows', function()
  preview.setup({})
  preview.open()
  local old_lines, old_cols = vim.o.lines, vim.o.columns
  vim.o.lines = 50
  vim.o.columns = 160
  api.nvim_exec_autocmds('VimResized', {})
  vim.wait(200, function()
    return false
  end)
  ok(preview.is_open())
  local w = bridge.windows()
  ok(w.menu and w.docs, 'windows remain open after resize')
  vim.o.lines = old_lines
  vim.o.columns = old_cols
  preview.close()
  assert_restored()
end)

-------------------------------------------------------------------------------
-- Runner
-------------------------------------------------------------------------------

local passed = 0
for _, entry in ipairs(tests) do
  local ok_run, err = xpcall(entry.fn, debug.traceback)
  if not ok_run then
    if preview.is_open() then
      pcall(preview.close)
    end
    io.stderr:write('\nFAIL: ' .. entry.name .. '\n' .. tostring(err) .. '\n')
    vim.cmd('cq 1')
  end
  passed = passed + 1
  io.stdout:write('ok - ' .. entry.name .. '\n')
end

io.stdout:write('\n' .. passed .. ' tests passed\n')
vim.cmd('qa!')
