--- blink_preview.nvim: preview and cycle blink.cmp popup window styles.
local api = vim.api

local bridge = require('blink_preview.bridge')
local stage = require('blink_preview.stage')
local styles = require('blink_preview.styles')
local config = require('blink_preview.config')

local M = {}

local state = {
  active = false,
  options = nil,
  keymaps = nil,
  snapshot = nil,
  presets = nil,
  preset_idx = 1,
  style = nil,
  modified = false,
  selected_idx = 1,
  stage_win = nil,
  stage_tab = nil,
  stage_buf = nil,
}

local function current_preset()
  return state.presets and state.presets[state.preset_idx]
end

local function current_snippet()
  if not state.active or not state.style then
    return ''
  end
  local preset = current_preset()
  return styles.snippet(state.style, {
    preset_name = preset and preset.name or 'Custom',
    modified = state.modified,
  })
end

local function recompute_modified()
  local preset = current_preset()
  if not preset then
    state.modified = false
    return false
  end
  state.modified = not vim.deep_equal(state.style, preset.style)
  return state.modified
end

local function config_float_opts()
  return {
    snippet = current_snippet(),
    on_yank = function()
      M.yank_config()
    end,
  }
end

local function refresh()
  if not state.active then
    return
  end
  recompute_modified()
  if not (state.stage_win and api.nvim_win_is_valid(state.stage_win)) then
    return
  end

  api.nvim_set_current_win(state.stage_win)
  stage.render(state)
  local call_ok, shown, err = pcall(bridge.show, state.style, state.selected_idx)
  if not call_ok then
    shown, err = false, shown
  end
  if not shown then
    vim.notify('blink_preview: ' .. tostring(err), vim.log.levels.ERROR)
    M.close()
    return
  end
  if stage.is_config_open(state) then
    stage.update_config(state, config_float_opts())
  end
end

local function map_stage(lhs, fn, desc)
  vim.keymap.set('n', lhs, fn, {
    buffer = state.stage_buf,
    nowait = true,
    silent = true,
    desc = 'blink_preview: ' .. desc,
  })
end

local function map_action(action, fn, desc)
  local keys = state.keymaps and state.keymaps[action]
  if keys == nil or keys == false then
    return
  end
  if type(keys) == 'string' then
    keys = { keys }
  end
  for _, lhs in ipairs(keys) do
    map_stage(lhs, fn, desc)
  end
end

local function tweak(mutator)
  if not state.active then
    return
  end
  mutator(state.style)
  refresh()
end

local function set_preset(idx)
  if not state.active or not state.presets then
    return
  end
  idx = ((idx - 1) % #state.presets) + 1
  state.preset_idx = idx
  state.style = vim.deepcopy(state.presets[idx].style)
  state.modified = false
  refresh()
end

local function setup_keymaps()
  map_action('next_preset', function()
    M.next_preset()
  end, 'next preset')
  map_action('prev_preset', function()
    M.prev_preset()
  end, 'previous preset')

  local presets = #state.presets
  for i = 1, math.min(9, presets) do
    map_stage(tostring(i), function()
      M.jump_preset(i)
    end, 'jump to preset ' .. i)
  end

  map_action('menu_border', function()
    tweak(function(style)
      style.menu_border = styles.next_border(style.menu_border, 1)
    end)
  end, 'cycle menu border')
  map_action('doc_border', function()
    tweak(function(style)
      style.doc_border = styles.next_border(style.doc_border, 1)
    end)
  end, 'cycle docs/signature border')
  map_action('menu_direction', function()
    tweak(function(style)
      style.menu_direction = styles.next_direction(style.menu_direction, 1)
    end)
  end, 'cycle menu direction')
  map_action('doc_side', function()
    tweak(function(style)
      style.doc_side = styles.next_doc_side(style.doc_side, 1)
      if style.doc_side ~= 'custom' then
        style.doc_priority = nil
      end
    end)
  end, 'cycle docs side')
  map_action('layout', function()
    tweak(function(style)
      style.layout = styles.next_layout(style.layout, 1)
      style.columns = styles.layout_columns(style.layout)
      style.align_to = 'label'
    end)
  end, 'cycle menu layout')
  map_action('max_height', function()
    tweak(function(style)
      style.menu_max_height = styles.next_max_height(style.menu_max_height, 1)
    end)
  end, 'cycle menu max height')
  map_action('winblend', function()
    tweak(function(style)
      style.winblend = styles.next_winblend(style.winblend, 1)
    end)
  end, 'cycle winblend')
  map_action('scrollbar', function()
    tweak(function(style)
      style.scrollbar = not style.scrollbar
    end)
  end, 'toggle scrollbar')
  map_action('docs', function()
    tweak(function(style)
      style.docs = not style.docs
    end)
  end, 'toggle documentation window')
  map_action('signature', function()
    tweak(function(style)
      style.signature = not style.signature
    end)
  end, 'toggle signature window')

  map_action('select_next', function()
    M.select_item(1)
  end, 'select next item')
  map_action('select_prev', function()
    M.select_item(-1)
  end, 'select previous item')

  map_action('config', function()
    M.toggle_config()
  end, 'show config snippet')
  map_action('yank', function()
    M.yank_config()
  end, 'yank config snippet')
  map_action('quit', function()
    M.close()
  end, 'close preview')
end

local function setup_autocmds()
  local group = api.nvim_create_augroup('BlinkPreview', { clear = true })

  api.nvim_create_autocmd('BufWipeout', {
    group = group,
    buffer = state.stage_buf,
    callback = function()
      if state.active then
        vim.schedule(function()
          if state.active then
            M.close()
          end
        end)
      end
    end,
  })

  api.nvim_create_autocmd('VimResized', {
    group = group,
    callback = function()
      if not state.active or not state.stage_win or not api.nvim_win_is_valid(state.stage_win) then
        return
      end
      if api.nvim_get_current_tabpage() ~= state.stage_tab then
        return
      end
      vim.schedule(function()
        if not state.active or not state.stage_win or not api.nvim_win_is_valid(state.stage_win) then
          return
        end
        if stage.is_config_open(state) then
          stage.close_config(state)
        end
        refresh()
      end)
    end,
  })
end

function M.setup(opts)
  state.options = config.setup(opts)
  state.keymaps = state.options.keymaps
end

function M.open()
  if state.active then
    if state.stage_tab and api.nvim_tabpage_is_valid(state.stage_tab) then
      api.nvim_set_current_tabpage(state.stage_tab)
    end
    return
  end

  if not state.options then
    state.options = config.setup({})
  end
  state.keymaps = state.options.keymaps

  local ok, snapshot_or_err = bridge.open()
  if not ok then
    vim.notify('blink_preview: ' .. tostring(snapshot_or_err), vim.log.levels.ERROR)
    return
  end

  state.snapshot = snapshot_or_err
  state.presets = styles.build_presets(state.snapshot)
  state.preset_idx = 1
  state.style = vim.deepcopy(state.presets[1].style)
  state.modified = false
  state.selected_idx = 1
  state.active = true

  local created, err = pcall(stage.create, state)
  if not created then
    state.active = false
    pcall(bridge.close)
    pcall(stage.destroy, state)
    state.presets = nil
    state.snapshot = nil
    state.style = nil
    vim.notify('blink_preview: failed to create preview stage: ' .. tostring(err), vim.log.levels.ERROR)
    return
  end

  setup_keymaps()
  setup_autocmds()
  refresh()
end

function M.close()
  if not state.active then
    return
  end
  state.active = false

  local ok, err = pcall(bridge.close)
  pcall(stage.destroy, state)
  pcall(api.nvim_del_augroup_by_name, 'BlinkPreview')

  state.presets = nil
  state.snapshot = nil
  state.style = nil
  state.modified = false
  state.selected_idx = 1
  state.stage_win = nil
  state.stage_tab = nil
  state.stage_buf = nil

  if not ok then
    vim.notify('blink_preview: failed to restore blink.cmp state: ' .. tostring(err), vim.log.levels.ERROR)
  end
end

function M.toggle()
  if state.active then
    M.close()
  else
    M.open()
  end
end

function M.next_preset()
  if state.active then
    set_preset(state.preset_idx + 1)
  end
end

function M.prev_preset()
  if state.active then
    set_preset(state.preset_idx - 1)
  end
end

function M.jump_preset(idx)
  if state.active and type(idx) == 'number' then
    set_preset(idx)
  end
end

function M.select_item(delta)
  if not state.active then
    return
  end
  local items = bridge.items()
  if #items == 0 then
    return
  end
  state.selected_idx = ((state.selected_idx - 1 + (delta or 1)) % #items) + 1
  bridge.select(state.selected_idx)
  if state.stage_win and api.nvim_win_is_valid(state.stage_win) then
    stage.render(state)
  end
  if stage.is_config_open(state) then
    stage.update_config(state, config_float_opts())
  end
end

function M.toggle_config()
  if not state.active then
    return
  end
  stage.toggle_config(state, config_float_opts())
end

function M.yank_config()
  if not state.active then
    return
  end
  local snippet = current_snippet()
  vim.fn.setreg('"', snippet)
  local ok_clip = pcall(vim.fn.setreg, '+', snippet)
  if ok_clip then
    vim.notify('blink_preview: config yanked to clipboard (+ and " registers)', vim.log.levels.INFO)
  else
    vim.notify('blink_preview: config yanked to the " register', vim.log.levels.INFO)
  end
  return snippet
end

function M.snippet()
  return current_snippet()
end

function M.is_config_open()
  return state.active and stage.is_config_open(state)
end

function M.is_open()
  return state.active
end

function M.status()
  if not state.active then
    return { active = false }
  end
  local preset = current_preset()
  return {
    active = true,
    preset_idx = state.preset_idx,
    preset_name = preset and preset.name or nil,
    modified = state.modified,
    selected_idx = state.selected_idx,
    style = state.style,
    snippet = current_snippet(),
  }
end

return M
