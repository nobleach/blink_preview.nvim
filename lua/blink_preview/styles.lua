--- Style model, curated presets, option cycles, and blink.cmp config snippet generation.
local M = {}

local UNICODE_BORDER = { '🭽', '▔', '🭾', '▕', '🭿', '▁', '🭼', '▏' }
M.unicode_border = UNICODE_BORDER

--- Values cycled by the individual option keys.
M.borders = { 'rounded', 'single', 'double', 'solid', 'shadow', 'padded', 'none', 'auto', 'unicode' }
M.directions = { { 's', 'n' }, { 'n', 's' } }
-- blink.cmp's default docs priority is east-first (e, w, n, s / e, w, s, n),
-- so `'e'` is the "auto" baseline and cycling starts there.
M.doc_sides = { 'e', 'w', 'n', 's' }
M.winblends = { 0, 10, 20, 30 }
M.max_heights = { 6, 8, 10, 12, 15 }

M.layouts = {
  {
    name = 'default',
    description = 'kind icon, then label + description',
    columns = { { 'kind_icon' }, { 'label', 'label_description', gap = 1 } },
  },
  {
    name = 'nvim-cmp',
    description = 'label + description, then kind icon + kind',
    columns = { { 'label', 'label_description', gap = 1 }, { 'kind_icon', 'kind', gap = 1 } },
  },
  {
    name = 'kind-first',
    description = 'kind icon + kind, then label + description',
    columns = { { 'kind_icon', 'kind', gap = 1 }, { 'label', 'label_description', gap = 1 } },
  },
  {
    name = 'label-only',
    description = 'compact icon + label',
    columns = { { 'kind_icon' }, { 'label' } },
  },
  {
    name = 'detailed',
    description = 'label + description with source name',
    columns = { { 'kind_icon' }, { 'label', 'label_description', gap = 1 }, { 'source_name' } },
  },
  {
    name = 'all',
    description = 'kind icon, label, kind text, and source name',
    columns = {
      { 'kind_icon' },
      { 'label', 'label_description', gap = 1 },
      { 'kind' },
      { 'source_name' },
    },
  },
}

M.layouts_by_name = {}
for _, layout in ipairs(M.layouts) do
  M.layouts_by_name[layout.name] = layout
end

local DEFAULT_DOC_PRIORITY = {
  menu_north = { 'e', 'w', 'n', 's' },
  menu_south = { 'e', 'w', 's', 'n' },
}

local BASE_STYLE = {
  menu_border = 'rounded',
  doc_border = 'rounded',
  menu_direction = { 's', 'n' },
  doc_side = 'e',
  layout = 'default',
  winblend = 0,
  scrollbar = true,
  menu_max_height = 10,
  docs = true,
  signature = false,
}

--- Curated full styles. The first preset is generated dynamically from the
--- user's live blink.cmp configuration.
M.presets = {
  {
    name = 'Current setup',
    description = 'Your live blink.cmp configuration, before any preview changes.',
    current = true,
  },
  {
    name = 'Classic Rounded',
    description = 'Rounded borders, docs to the right, default columns.',
    menu_border = 'rounded',
    doc_border = 'rounded',
    doc_side = 'e',
    layout = 'default',
  },
  {
    name = 'Single · Docs West',
    description = 'Single-line borders with the documentation window on the left.',
    menu_border = 'single',
    doc_border = 'single',
    doc_side = 'w',
    layout = 'default',
  },
  {
    name = 'Double · Compact',
    description = 'Double borders, a shorter menu, and docs on the right.',
    menu_border = 'double',
    doc_border = 'double',
    menu_max_height = 6,
    doc_side = 'e',
    layout = 'default',
  },
  {
    name = 'No Border · Blended',
    description = 'Borderless, 20% transparent windows with the scrollbar gutter.',
    menu_border = 'none',
    doc_border = 'none',
    winblend = 20,
    doc_side = 'e',
    layout = 'default',
  },
  {
    name = 'Minimal · Menu Only',
    description = 'Label-only menu with no documentation window.',
    menu_border = 'single',
    doc_border = 'single',
    layout = 'label-only',
    docs = false,
    menu_max_height = 8,
  },
  {
    name = 'Padded · Signature Help',
    description = 'Padded windows with the signature help popup above the menu.',
    menu_border = 'padded',
    doc_border = 'padded',
    layout = 'default',
    signature = true,
    doc_side = 'e',
  },
  {
    name = 'Shadow · Detailed',
    description = 'Shadow borders, docs on the left, with source names shown.',
    menu_border = 'shadow',
    doc_border = 'shadow',
    layout = 'detailed',
    doc_side = 'w',
  },
  {
    name = 'Unicode Box · All Columns',
    description = 'Box-drawing border with kind and source columns.',
    menu_border = 'unicode',
    doc_border = 'unicode',
    layout = 'all',
    doc_side = 'e',
  },
}

--- Resolve a style border spec to the value blink.cmp's window expects.
--- `'auto'` mirrors blink.cmp's own `pick_border`: use `vim.o.winborder` when
--- available, otherwise fall back to `default`.
function M.resolve_border(border, default)
  if border == 'auto' then
    if vim.fn.exists('&winborder') == 1 and vim.o.winborder ~= '' then
      local winborder = vim.opt.winborder:get()
      return #winborder == 1 and winborder[1] or winborder
    end
    return default or 'none'
  elseif border == 'unicode' then
    return vim.deepcopy(UNICODE_BORDER)
  end
  return border
end

function M.border_label(border, default)
  if border == 'auto' then
    return 'auto (' .. M.border_label(M.resolve_border('auto', default), default) .. ')'
  elseif border == 'unicode' then
    return 'unicode box'
  elseif type(border) == 'table' then
    return 'custom box'
  elseif border == nil then
    return 'nil'
  end
  return tostring(border)
end

local function reorder(base, first)
  local out = { first }
  for _, dir in ipairs(base) do
    if dir ~= first then
      out[#out + 1] = dir
    end
  end
  return out
end

--- Returns the effective `direction_priority` table for the docs window.
function M.doc_priority(style)
  if style.doc_side == 'custom' and style.doc_priority then
    return vim.deepcopy(style.doc_priority)
  end

  local side = style.doc_side or 'e'
  if side == 'e' then
    return vim.deepcopy(DEFAULT_DOC_PRIORITY)
  elseif side == 'auto' or side == 'custom' then
    return vim.deepcopy(DEFAULT_DOC_PRIORITY)
  end

  return {
    menu_north = reorder(DEFAULT_DOC_PRIORITY.menu_north, side),
    menu_south = reorder(DEFAULT_DOC_PRIORITY.menu_south, side),
  }
end

--- Reverse of `doc_priority`: turn a live blink.cmp priority table into a
--- style side value plus an optional custom table.
function M.doc_side_from_priority(priority)
  if priority == nil then
    return 'e', nil
  end
  if vim.deep_equal(priority, DEFAULT_DOC_PRIORITY) then
    return 'e', nil
  end
  for _, side in ipairs({ 'w', 'n', 's' }) do
    if vim.deep_equal(priority, M.doc_priority({ doc_side = side })) then
      return side, nil
    end
  end
  return 'custom', vim.deepcopy(priority)
end

function M.layout_columns(name)
  local layout = M.layouts_by_name[name]
  return layout and vim.deepcopy(layout.columns) or nil
end

function M.match_layout(columns)
  if type(columns) ~= 'table' then
    return 'custom'
  end
  for _, layout in ipairs(M.layouts) do
    if vim.deep_equal(columns, layout.columns) then
      return layout.name
    end
  end
  return 'custom'
end

local function normalize_style(style)
  if style.layout ~= 'custom' then
    local columns = M.layout_columns(style.layout)
    if columns then
      style.columns = columns
      style.align_to = 'label'
    end
  end
  if style.doc_side ~= 'custom' then
    style.doc_priority = nil
  end
  if style.align_to == nil then
    style.align_to = 'label'
  end
  return style
end

function M.preset_style(preset, snapshot)
  if preset.current then
    local style = vim.deepcopy(snapshot)
    style.layout = style.layout or 'default'
    if style.layout ~= 'custom' then
      normalize_style(style)
    end
    return style
  end

  local style = vim.deepcopy(BASE_STYLE)
  for k, v in pairs(preset) do
    if k ~= 'name' and k ~= 'description' and k ~= 'current' then
      style[k] = vim.deepcopy(v)
    end
  end
  style.doc_priority = nil
  return normalize_style(style)
end

function M.build_presets(snapshot)
  local presets = {}
  for i, preset in ipairs(M.presets) do
    presets[i] = {
      name = preset.name,
      description = preset.description,
      style = M.preset_style(preset, snapshot),
    }
  end
  return presets
end

--- Build the style snapshot ("Current setup") from live blink.cmp data.
--- `info` fields: menu_cfg, docs_window_cfg, signature_enabled, docs_enabled,
--- menu_win_border, docs_win_border, menu_win_scrollbar, menu_columns,
--- menu_direction, docs_priority.
function M.snapshot_from_live(info)
  local function save_border(border)
    if type(border) == 'table' then
      if vim.deep_equal(border, UNICODE_BORDER) then
        return 'unicode'
      end
      return vim.deepcopy(border)
    end
    if border == nil then
      return 'auto'
    end
    return border
  end

  local doc_side, doc_priority = M.doc_side_from_priority(info.docs_priority)
  local columns = info.menu_columns
  local layout = M.match_layout(columns)
  local align_to = info.menu_align_to
  if type(align_to) ~= 'string' then
    align_to = 'label'
  end

  return {
    menu_border = save_border(info.menu_win_border),
    doc_border = save_border(info.docs_win_border),
    menu_direction = vim.deepcopy(info.menu_direction),
    doc_side = doc_side,
    doc_priority = doc_priority,
    layout = layout,
    columns = vim.deepcopy(columns),
    align_to = align_to,
    winblend = info.menu_cfg.winblend or 0,
    scrollbar = info.menu_win_scrollbar,
    menu_max_height = info.menu_cfg.max_height or 10,
    docs = info.docs_enabled,
    signature = info.signature_enabled,
  }
end

function M.direction_label(direction)
  local first = direction and direction[1]
  if first == 's' then
    return 'south first'
  elseif first == 'n' then
    return 'north first'
  elseif direction then
    return table.concat(direction, ' → ')
  end
  return '?'
end

--- Generic cycling through a list of values; `value` not in the list starts at
--- the first (or last when stepping backwards) entry.
function M.next_from_list(list, value, step)
  step = step or 1
  local idx
  for i, item in ipairs(list) do
    if vim.deep_equal(item, value) then
      idx = i
      break
    end
  end
  if idx == nil then
    idx = step < 0 and #list + 1 or 0
  end
  local next_idx = ((idx - 1 + step) % #list) + 1
  return vim.deepcopy(list[next_idx])
end

function M.next_border(value, step)
  local next_value = M.next_from_list(M.borders, value, step)
  return next_value
end

function M.next_direction(value, step)
  return M.next_from_list(M.directions, value, step)
end

function M.next_doc_side(value, step)
  return M.next_from_list(M.doc_sides, value, step)
end

function M.next_winblend(value, step)
  return M.next_from_list(M.winblends, value, step)
end

function M.next_max_height(value, step)
  return M.next_from_list(M.max_heights, value, step)
end

function M.next_layout(value, step)
  step = step or 1
  local idx
  for i, layout in ipairs(M.layouts) do
    if layout.name == value then
      idx = i
      break
    end
  end
  if idx == nil then
    idx = step < 0 and #M.layouts + 1 or 0
  end
  local next_idx = ((idx - 1 + step) % #M.layouts) + 1
  return M.layouts[next_idx].name
end

function M.layout_label(layout)
  return layout == 'custom' and 'custom' or layout
end

function M.doc_side_label(side)
  local labels = { auto = 'east', e = 'east', w = 'west', n = 'north', s = 'south', custom = 'custom' }
  return labels[side] or tostring(side)
end

--- Tiny Lua literal serializer, good enough for blink.cmp config values.
local function quote(s)
  return "'"
    .. s:gsub('\\', '\\\\'):gsub("'", "\\'"):gsub('\n', '\\n'):gsub('\r', '\\r')
    .. "'"
end

local function scalar(value)
  local t = type(value)
  if t == 'string' then
    return quote(value)
  elseif t == 'number' or t == 'boolean' then
    return tostring(value)
  elseif value == nil then
    return 'nil'
  end
  error('blink_preview: cannot serialize ' .. t)
end

local function sorted_keys(t, n)
  local keys = {}
  for k in pairs(t) do
    if not (type(k) == 'number' and k >= 1 and k <= n and k % 1 == 0) then
      keys[#keys + 1] = k
    end
  end
  table.sort(keys, function(a, b)
    return tostring(a) < tostring(b)
  end)
  return keys
end

local value_repr

local function inline_repr(t)
  local n = #t
  local parts = {}
  for i = 1, n do
    parts[#parts + 1] = value_repr(t[i], 0, true)
  end
  for _, k in ipairs(sorted_keys(t, n)) do
    local key = type(k) == 'number' and ('[' .. tostring(k) .. ']') or tostring(k)
    parts[#parts + 1] = key .. ' = ' .. value_repr(t[k], 0, true)
  end
  return '{ ' .. table.concat(parts, ', ') .. ' }'
end

value_repr = function(value, indent, force_inline)
  if type(value) ~= 'table' then
    return scalar(value)
  end
  if next(value) == nil then
    return '{}'
  end

  local inline = inline_repr(value)
  if force_inline or #inline <= 72 then
    return inline
  end

  local pad = string.rep('  ', indent + 1)
  local close_pad = string.rep('  ', indent)
  local lines = {}
  local n = #value
  for i = 1, n do
    lines[#lines + 1] = pad .. value_repr(value[i], indent + 1) .. ','
  end
  for _, k in ipairs(sorted_keys(value, n)) do
    local key = type(k) == 'number' and ('[' .. tostring(k) .. ']') or tostring(k)
    lines[#lines + 1] = pad .. key .. ' = ' .. value_repr(value[k], indent + 1) .. ','
  end
  return '{\n' .. table.concat(lines, '\n') .. '\n' .. close_pad .. '}'
end

M.serialize = value_repr

--- Generate the blink.cmp `opts` snippet equivalent to the given style.
function M.snippet(style, opts)
  opts = opts or {}
  local lines = {}
  local function add(line)
    lines[#lines + 1] = line
  end

  add('-- Generated by blink_preview.nvim')
  local preset = opts.preset_name or 'Custom'
  if opts.modified then
    preset = preset .. ' (customized)'
  end
  add('-- Preset: ' .. preset)
  add(
    '-- Preview-only: docs '
      .. (style.docs and 'on' or 'off')
      .. ', signature '
      .. (style.signature and 'on' or 'off')
  )
  add('')

  local function add_border(indent, field, border, default)
    local level = math.floor(#indent / 2)
    if border == 'auto' then
      local resolved = M.resolve_border('auto', default)
      add(
        indent
          .. '-- '
          .. field
          .. ' = nil, -- auto: follows vim.o.winborder (currently '
          .. value_repr(resolved, level, true)
          .. ')'
      )
    else
      add(indent .. field .. ' = ' .. value_repr(M.resolve_border(border, default), level) .. ',')
    end
  end

  add('completion = {')
  add('  menu = {')
  add_border('    ', 'border', style.menu_border, 'none')
  add('    winblend = ' .. tostring(style.winblend) .. ',')
  add('    scrollbar = ' .. tostring(style.scrollbar) .. ',')
  add('    max_height = ' .. tostring(style.menu_max_height) .. ',')
  add('    direction_priority = ' .. value_repr(style.menu_direction, 2) .. ',')
  add('    draw = {')
  if type(style.align_to) == 'function' then
    add('      -- align_to = <function from your config>,')
  else
    add('      align_to = ' .. value_repr(style.align_to, 3) .. ',')
  end
  if type(style.columns) == 'function' then
    add('      -- columns = <function from your config>,')
  else
    add('      columns = ' .. value_repr(style.columns, 3) .. ',')
  end
  add('    },')
  add('  },')
  add('  documentation = {')
  add('    window = {')
  add_border('      ', 'border', style.doc_border, 'padded')
  add('      winblend = ' .. tostring(style.winblend) .. ',')
  add('      scrollbar = ' .. tostring(style.scrollbar) .. ',')
  add('      direction_priority = ' .. value_repr(M.doc_priority(style), 3) .. ',')
  add('    },')
  add('  },')
  add('},')
  add('signature = {')
  add('  window = {')
  add_border('    ', 'border', style.doc_border, 'padded')
  add('    winblend = ' .. tostring(style.winblend) .. ',')
  add('    scrollbar = ' .. tostring(style.scrollbar) .. ',')
  add('  },')
  add('},')

  return table.concat(lines, '\n') .. '\n'
end

return M
