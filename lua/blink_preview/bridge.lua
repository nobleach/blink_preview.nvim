--- Bridge that drives the real blink.cmp popup windows with sample items.
---
--- blink.cmp builds its window objects once at module load time from the config
--- table, while its positioning code reads some fields through the config table
--- later. To preview styles faithfully we mutate those cached config tables in
--- place for the duration of the preview and restore them on close.
local M = {}

local api = vim.api
local styles = require('blink_preview.styles')
local samples = require('blink_preview.samples')

local state = {
  active = false,
  config = nil,
  mods = nil,
  orig = nil,
  snapshot = nil,
  style = nil,
  context = nil,
  items = nil,
  selected_idx = 1,
  stage_win = nil,
}

local function copy(value)
  return vim.deepcopy(value)
end

local function replace(dst, src)
  for k in pairs(dst) do
    dst[k] = nil
  end
  for k, v in pairs(src) do
    dst[k] = copy(v)
  end
end

local function expand_border(border)
  if type(border) ~= 'table' then
    return nil
  end
  local resolved = {}
  for _ = 1, 8 do
    for _, b in ipairs(border) do
      local ch = type(b) == 'string' and b or (type(b) == 'table' and b[1] or nil)
      if type(ch) == 'string' then
        resolved[#resolved + 1] = ch
      end
    end
    if #resolved >= 8 then
      break
    end
  end
  return resolved
end

--- Mirrors blink.cmp's own scrollbar gutter decision.
local function gutter_enabled(border)
  if border == 'padded' or border == 'none' then
    return true
  end
  if type(border) == 'table' then
    local resolved = expand_border(border) or {}
    local left = resolved[4]
    return left == nil or left == '' or left == ' '
  end
  return false
end

local function remake_scrollbar(win, enabled, border)
  local scrollbar = state.mods and state.mods.scrollbar
  if win.scrollbar then
    pcall(function()
      win.scrollbar.win:hide()
    end)
    pcall(function()
      win.scrollbar:update()
    end)
  end
  win.scrollbar = nil
  if enabled and scrollbar then
    win.scrollbar = scrollbar.new({ enable_gutter = gutter_enabled(border) })
  end
end

local function ensure_blink()
  -- If blink.cmp is lazy-loaded (e.g. lazy.nvim on InsertEnter), ask the plugin
  -- manager to load it now so its user configuration is applied.
  if package.loaded['blink.cmp.config'] == nil and vim.fn.exists(':Lazy') == 2 then
    pcall(vim.cmd, 'Lazy load blink.cmp')
  end

  local ok, config = pcall(require, 'blink.cmp.config')
  if not ok then
    return nil, nil, 'blink_preview.nvim requires saghen/blink.cmp '
      .. '(https://github.com/saghen/blink.cmp): '
      .. tostring(config)
  end

  local paths = {
    menu = 'blink.cmp.completion.windows.menu',
    docs = 'blink.cmp.completion.windows.documentation',
    signature = 'blink.cmp.signature.window',
    render = 'blink.cmp.completion.windows.render',
    scrollbar = 'blink.cmp.lib.window.scrollbar',
    context = 'blink.cmp.completion.trigger.context',
  }
  local mods = {}
  for name, path in pairs(paths) do
    local loaded, mod = pcall(require, path)
    if not loaded then
      return nil, nil, 'blink_preview.nvim could not load ' .. path .. ' from blink.cmp: ' .. tostring(mod)
    end
    mods[name] = mod
  end

  local required = {
    { mods.menu, 'open_with_items' },
    { mods.menu, 'open' },
    { mods.menu, 'close' },
    { mods.menu, 'update_position' },
    { mods.menu, 'set_selected_item_idx' },
    { mods.docs, 'show_item' },
    { mods.docs, 'close' },
    { mods.signature, 'open_with_signature_help' },
    { mods.signature, 'close' },
    { mods.context, 'new' },
  }
  for _, check in ipairs(required) do
    if type(check[1][check[2]]) ~= 'function' then
      return nil, nil, 'blink_preview.nvim: unsupported blink.cmp version (missing ' .. check[2] .. ')'
    end
  end

  local windows = {
    { mods.menu, 'menu' },
    { mods.docs, 'documentation' },
    { mods.signature, 'signature' },
  }
  for _, check in ipairs(windows) do
    local mod = check[1]
    if not (mod.win and mod.win.config) then
      return nil, nil, 'blink_preview.nvim: unsupported blink.cmp version (missing ' .. check[2] .. ' window)'
    end
  end

  return config, mods
end

local function capture_style_snapshot(config, mods)
  local menu_cfg = config.completion.menu
  local docs_cfg = config.completion.documentation

  local direction = menu_cfg.direction_priority
  if type(direction) == 'function' then
    local ok, result = pcall(direction)
    direction = ok and result or nil
  end
  if type(direction) ~= 'table' or #direction == 0 then
    direction = { 's', 'n' }
  end
  direction = copy(direction)

  local columns = menu_cfg.draw.columns
  if type(columns) == 'function' then
    local ok, result = pcall(columns, {}, {})
    if ok and type(result) == 'table' then
      columns = result
    end
  end
  if type(columns) ~= 'table' then
    columns = styles.layout_columns('default')
  end

  return styles.snapshot_from_live({
    menu_cfg = menu_cfg,
    docs_window_cfg = docs_cfg.window,
    signature_enabled = config.signature.enabled == true,
    docs_enabled = docs_cfg.enabled ~= false,
    menu_win_border = mods.menu.win.config.border,
    docs_win_border = mods.docs.win.config.border,
    menu_win_scrollbar = mods.menu.win.config.scrollbar == true,
    menu_columns = columns,
    menu_direction = direction,
    docs_priority = docs_cfg.window.direction_priority,
    menu_align_to = menu_cfg.draw.align_to,
  })
end

local function disable_auto_show(menu)
  if not menu.auto_show then
    return
  end
  if menu.auto_show.timer then
    pcall(function()
      menu.auto_show.timer:stop()
    end)
  end
  menu.auto_show.timer_key = ''
  menu.auto_show.enabled = function()
    return false
  end
  menu.auto_show.delay_ms = function()
    return 0
  end
end

function M.open()
  if state.active then
    return true, state.snapshot
  end

  local config, mods, err = ensure_blink()
  if not config then
    return false, err
  end

  local snapshot = capture_style_snapshot(config, mods)
  local menu, docs, signature = mods.menu, mods.docs, mods.signature
  local orig = {
    menu_cfg = copy(config.completion.menu),
    docs_window_cfg = copy(config.completion.documentation.window),
    sig_window_cfg = copy(config.signature.window),
    menu_win_cfg = copy(menu.win.config),
    docs_win_cfg = copy(docs.win.config),
    sig_win_cfg = copy(signature.win.config),
  }

  state.active = true
  state.config = config
  state.mods = mods
  state.orig = orig
  state.snapshot = snapshot
  state.style = nil
  state.context = nil
  -- Populate items eagerly so the stage header can show the item count on first render.
  state.items = samples.items()
  state.selected_idx = 1

  disable_auto_show(menu)
  return true, snapshot
end

function M.set_stage_window(win)
  state.stage_win = win
end

local function build_window_cfg(orig_win_cfg, overrides)
  local desired = copy(orig_win_cfg)
  for k, v in pairs(overrides) do
    desired[k] = copy(v)
  end
  return desired
end

--- Apply a style to blink.cmp's cached windows and show them at the cursor of
--- the current window (the preview stage).
function M.show(style, selected_idx)
  if not state.active then
    return false, 'preview is not active'
  end

  local config = state.config
  local mods = state.mods
  local orig = state.orig
  local menu, docs, signature = mods.menu, mods.docs, mods.signature

  -- Close first so window-level options (border, winblend, ...) are re-applied.
  pcall(function()
    signature.close()
  end)
  pcall(function()
    docs.close()
  end)
  pcall(function()
    menu.close()
  end)
  disable_auto_show(menu)

  local menu_border = styles.resolve_border(style.menu_border, 'none')
  local doc_border = styles.resolve_border(style.doc_border, 'padded')
  local docs_priority = styles.doc_priority(style)

  local desired_menu_cfg = copy(orig.menu_cfg)
  desired_menu_cfg.border = copy(menu_border)
  desired_menu_cfg.winblend = style.winblend
  desired_menu_cfg.scrollbar = style.scrollbar
  desired_menu_cfg.max_height = style.menu_max_height
  desired_menu_cfg.direction_priority = copy(style.menu_direction)
  desired_menu_cfg.draw = copy(orig.menu_cfg.draw)
  desired_menu_cfg.draw.columns = copy(style.columns)
  desired_menu_cfg.draw.align_to = style.align_to

  local desired_docs_window = copy(orig.docs_window_cfg)
  desired_docs_window.border = copy(doc_border)
  desired_docs_window.winblend = style.winblend
  desired_docs_window.scrollbar = style.scrollbar
  desired_docs_window.direction_priority = copy(docs_priority)
  -- Modest minimums make the preferred side visible on common terminal sizes;
  -- blink.cmp still falls back to another side when space runs out.
  desired_docs_window.desired_min_width = math.min(orig.docs_window_cfg.desired_min_width or 50, 35)
  desired_docs_window.desired_min_height = math.min(orig.docs_window_cfg.desired_min_height or 10, 8)

  local desired_sig_window = copy(orig.sig_window_cfg)
  desired_sig_window.border = copy(doc_border)
  desired_sig_window.winblend = style.winblend
  desired_sig_window.scrollbar = style.scrollbar

  local desired_menu_win = build_window_cfg(orig.menu_win_cfg, {
    border = menu_border,
    winblend = style.winblend,
    max_height = style.menu_max_height,
    scrollbar = style.scrollbar,
  })
  local desired_docs_win = build_window_cfg(orig.docs_win_cfg, {
    border = doc_border,
    winblend = style.winblend,
    scrollbar = style.scrollbar,
  })
  local desired_sig_win = build_window_cfg(orig.sig_win_cfg, {
    border = doc_border,
    winblend = style.winblend,
    scrollbar = style.scrollbar,
  })

  -- Apply in place: blink.cmp modules keep references to these tables.
  replace(config.completion.menu, desired_menu_cfg)
  replace(config.completion.documentation.window, desired_docs_window)
  replace(config.signature.window, desired_sig_window)
  replace(menu.win.config, desired_menu_win)
  replace(docs.win.config, desired_docs_win)
  replace(signature.win.config, desired_sig_win)

  remake_scrollbar(menu.win, style.scrollbar, menu_border)
  remake_scrollbar(docs.win, style.scrollbar, doc_border)
  remake_scrollbar(signature.win, style.scrollbar, doc_border)

  menu.renderer = mods.render.new(copy(config.completion.menu.draw))

  state.style = style
  state.items = samples.items()
  local items = state.items
  local idx = math.max(1, math.min(tonumber(selected_idx) or 1, #items))
  state.selected_idx = idx

  local stage_win = state.stage_win
  if stage_win and api.nvim_win_is_valid(stage_win) and api.nvim_get_current_win() ~= stage_win then
    api.nvim_set_current_win(stage_win)
  end

  local context = samples.make_context(mods.context)
  state.context = context

  menu.open_with_items(context, items)
  menu.open()
  menu.set_selected_item_idx(idx)
  menu.update_position()

  if style.signature then
    local ok, err = pcall(signature.open_with_signature_help, context, samples.signature_help())
    if not ok then
      vim.notify('blink_preview: signature preview failed: ' .. tostring(err), vim.log.levels.WARN)
    end
  end

  if style.docs then
    local ok, err = pcall(docs.show_item, context, items[idx])
    if not ok then
      vim.notify('blink_preview: documentation preview failed: ' .. tostring(err), vim.log.levels.WARN)
    else
      pcall(docs.update_position)
    end
  end

  return true
end

--- Change the selected completion item and refresh its documentation.
function M.select(idx)
  if not state.active or not state.context or not state.items then
    return
  end
  idx = math.max(1, math.min(tonumber(idx) or 1, #state.items))
  state.selected_idx = idx
  pcall(state.mods.menu.set_selected_item_idx, idx)
  if state.style and state.style.docs then
    pcall(state.mods.docs.show_item, state.context, state.items[idx])
    pcall(state.mods.docs.update_position)
  end
end

--- Close preview windows and restore blink.cmp's original configuration.
function M.close()
  if not state.active then
    return
  end

  local config = state.config
  local mods = state.mods
  local orig = state.orig
  local menu, docs, signature = mods.menu, mods.docs, mods.signature

  state.active = false

  pcall(function()
    signature.close()
  end)
  pcall(function()
    docs.close()
  end)
  pcall(function()
    menu.close()
  end)

  -- Restore config tables in place: blink.cmp modules keep references to them.
  replace(config.completion.menu, orig.menu_cfg)
  replace(config.completion.documentation.window, orig.docs_window_cfg)
  replace(config.signature.window, orig.sig_window_cfg)
  replace(menu.win.config, orig.menu_win_cfg)
  replace(docs.win.config, orig.docs_win_cfg)
  replace(signature.win.config, orig.sig_win_cfg)

  remake_scrollbar(menu.win, orig.menu_win_cfg.scrollbar, orig.menu_win_cfg.border)
  remake_scrollbar(docs.win, orig.docs_win_cfg.scrollbar, orig.docs_win_cfg.border)
  remake_scrollbar(signature.win, orig.sig_win_cfg.scrollbar, orig.sig_win_cfg.border)

  -- Reset runtime state so real completions behave as if the preview never ran.
  menu.renderer = nil
  menu.context = nil
  menu.items = {}
  menu.selected_item_idx = nil
  if menu.auto_show then
    if menu.auto_show.timer then
      pcall(function()
        menu.auto_show.timer:stop()
      end)
    end
    menu.auto_show.timer_key = ''
    if type(menu.reset_auto_show) == 'function' then
      pcall(menu.reset_auto_show)
    end
  end
  if docs.auto_show_timer then
    pcall(function()
      docs.auto_show_timer:stop()
    end)
  end
  docs.shown_item = nil
  signature.context = nil
  signature.signature_help = nil
  signature.shown_signature = nil

  state.config = nil
  state.mods = nil
  state.orig = nil
  state.snapshot = nil
  state.style = nil
  state.context = nil
  state.items = nil
  state.selected_idx = 1
  state.stage_win = nil
end

function M.is_active()
  return state.active
end

function M.snapshot()
  return state.snapshot
end

function M.items()
  return state.items or {}
end

function M.selected_idx()
  return state.selected_idx
end

function M.style()
  return state.style
end

--- Current blink.cmp preview window ids (nil when a window is hidden/closed).
function M.windows()
  if not state.active then
    return { menu = nil, docs = nil, signature = nil }
  end
  local function winid(wrapper)
    local ok, is_open = pcall(function()
      return wrapper.win:is_open()
    end)
    if not ok or not is_open then
      return nil
    end
    return wrapper.win:get_win()
  end
  return {
    menu = winid(state.mods.menu),
    docs = winid(state.mods.docs),
    signature = winid(state.mods.signature),
    menu_win = state.mods.menu.win,
    docs_win = state.mods.docs.win,
    signature_win = state.mods.signature.win,
  }
end

return M
