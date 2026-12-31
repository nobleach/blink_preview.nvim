--- Preview stage: a scratch tab that hosts the sample buffer, header, key hints,
--- and the optional config snippet floating window.
local M = {}

local api = vim.api
local styles = require('blink_preview.styles')
local samples = require('blink_preview.samples')
local bridge = require('blink_preview.bridge')

local ns = api.nvim_create_namespace('blink_preview_stage')

local function seg(text, hl)
  return { text = text, hl = hl }
end

local function key_display(keys)
  if keys == nil or keys == false then
    return nil
  end
  if type(keys) == 'table' then
    return table.concat(keys, '/')
  end
  return tostring(keys)
end

local function first_key(keys)
  if keys == nil or keys == false then
    return nil
  end
  if type(keys) == 'table' then
    return keys[1]
  end
  return tostring(keys)
end

local function field_line(prefix, fields)
  local parts = { seg(prefix, 'Comment') }
  for i, field in ipairs(fields) do
    if i > 1 then
      parts[#parts + 1] = seg('  ·  ', 'Comment')
    end
    parts[#parts + 1] = seg(field[1] .. ' ', 'Comment')
    parts[#parts + 1] = seg(field[2], 'Identifier')
  end
  return parts
end

local function hint_line(entries)
  local parts = {}
  local count = 0
  for _, entry in ipairs(entries) do
    local keys = key_display(entry[1])
    if keys and keys ~= '' then
      if count > 0 then
        parts[#parts + 1] = seg('   ')
      end
      parts[#parts + 1] = seg(' ' .. keys, 'Special')
      parts[#parts + 1] = seg(' ' .. entry[2], 'Comment')
      count = count + 1
    end
  end
  return parts
end

local function build_header(state, width)
  local style = state.style
  local preset = state.presets[state.preset_idx]
  local keymaps = state.keymaps or {}
  local lines = {}

  local right = string.format('preset %d/%d%s', state.preset_idx, #state.presets, state.modified and ' · customized' or '')
  local left_width = api.nvim_strwidth(' blink_preview.nvim  ·  ' .. preset.name)
  local right_width = api.nvim_strwidth(right) + 1
  local gap = math.max(2, width - left_width - right_width)
  lines[#lines + 1] = {
    seg(' blink_preview.nvim', 'Title'),
    seg('  ·  ', 'Comment'),
    seg(preset.name, 'Title'),
    seg(string.rep(' ', gap) .. right, 'Comment'),
  }
  lines[#lines + 1] = { seg(string.rep('─', math.max(1, width)), 'Comment') }
  lines[#lines + 1] = { seg(' ' .. preset.description, 'Comment') }

  local menu_border = styles.border_label(style.menu_border, 'none')
  local doc_border = styles.border_label(style.doc_border, 'padded')
  local items = bridge.items()
  local selected = items[state.selected_idx]
  local selected_label = selected and selected.label or '?'

  lines[#lines + 1] = field_line(' menu   ', {
    { 'border', menu_border },
    { 'layout', styles.layout_label(style.layout) },
    { 'direction', styles.direction_label(style.menu_direction) },
  })
  lines[#lines + 1] = field_line('        ', {
    { 'height', tostring(style.menu_max_height) },
    { 'winblend', tostring(style.winblend) },
    { 'scrollbar', style.scrollbar and 'on' or 'off' },
  })
  lines[#lines + 1] = field_line(' docs   ', {
    { 'window', style.docs and 'on' or 'off' },
    { 'border', doc_border },
    { 'side', styles.doc_side_label(style.doc_side) },
    { 'signature', style.signature and 'on' or 'off' },
  })
  lines[#lines + 1] = field_line(' item   ', {
    { 'selected', string.format('%d/%d', state.selected_idx, #items) },
    { 'label', selected_label },
  })

  lines[#lines + 1] = { seg('') }

  local select_next = first_key(keymaps.select_next)
  local select_prev = first_key(keymaps.select_prev)
  local select_pair = (select_next and select_prev) and (select_next .. '/' .. select_prev) or (select_next or select_prev)

  lines[#lines + 1] = hint_line({
    { keymaps.next_preset, 'preset' },
    { keymaps.prev_preset, 'prev' },
    { '1-9', 'jump' },
    { keymaps.menu_border, 'menu border' },
    { keymaps.doc_border, 'docs border' },
  })
  lines[#lines + 1] = hint_line({
    { keymaps.menu_direction, 'menu direction' },
    { keymaps.doc_side, 'docs side' },
    { keymaps.layout, 'layout' },
    { keymaps.max_height, 'max height' },
    { keymaps.winblend, 'winblend' },
  })
  lines[#lines + 1] = hint_line({
    { keymaps.scrollbar, 'scrollbar' },
    { keymaps.docs, 'docs window' },
    { keymaps.signature, 'signature window' },
    { select_pair, 'select item' },
    { keymaps.config, 'config' },
    { keymaps.yank, 'yank' },
    { first_key(keymaps.quit), 'quit' },
  })

  return lines
end

--- Render header, sample code, and place the cursor at the end of the sample
--- line so blink.cmp's context sees the keyword `re`.
function M.render(state)
  local win = state.stage_win
  local buf = state.stage_buf
  if not (win and api.nvim_win_is_valid(win) and buf and api.nvim_buf_is_valid(buf)) then
    return
  end

  local height = math.max(1, api.nvim_win_get_height(win))
  local width = math.max(1, api.nvim_win_get_width(win))
  local header = build_header(state, width)

  local before = samples.before_sample
  local after = samples.after_sample

  -- Center the code block horizontally so both sides have room for the docs window.
  local longest = #samples.sample_line
  for _, line in ipairs(before) do
    longest = math.max(longest, #line)
  end
  for _, line in ipairs(after) do
    longest = math.max(longest, #line)
  end
  -- Move the code horizontally depending on where the docs window wants to go,
  -- so the preferred side has room to show the full window.
  local prefer_west = state.style and state.style.docs and state.style.doc_side == 'w'
  local target_cursor_col = math.floor(width * (prefer_west and 0.65 or 0.28))
  local margin_width = math.max(0, math.min(width - longest, target_cursor_col - #samples.sample_line))
  local margin = string.rep(' ', margin_width)
  local sample_col = #margin + #samples.sample_line

  -- Keep enough room for the code sample in short windows by dropping hint lines.
  while #header > 1 and (#header + #before + 1 + #after) > height do
    table.remove(header)
  end

  local header_count = #header
  local min_row = header_count + #before + 1
  local max_row = math.max(min_row, height - #after)
  local sample_row = math.max(min_row, math.min(max_row, math.floor(height * 0.58)))
  if sample_row > height then
    sample_row = math.max(1, height - #after)
  end

  local lines = {}
  local marks = {}
  local function push_line(segments)
    local parts = {}
    local col = 0
    local row = #lines -- 0-based row for extmarks
    for _, s in ipairs(segments) do
      parts[#parts + 1] = s.text
      local start_col = col
      col = col + #s.text
      if s.hl and #s.text > 0 then
        marks[#marks + 1] = { row = row, start_col = start_col, end_col = col, hl = s.hl }
      end
    end
    lines[#lines + 1] = table.concat(parts)
  end

  for _, line in ipairs(header) do
    push_line(line)
  end

  local before_count = math.min(#before, math.max(0, sample_row - 1 - #lines))
  local padding = sample_row - 1 - #lines - before_count
  for _ = 1, padding do
    push_line({ seg('') })
  end
  for i = #before - before_count + 1, #before do
    if i >= 1 then
      push_line({ seg(margin .. before[i]) })
    end
  end
  while #lines < sample_row - 1 do
    push_line({ seg('') })
  end

  push_line({ seg(margin .. samples.sample_line) })
  for _, code_line in ipairs(after) do
    if #lines < height then
      push_line({ seg(code_line == '' and '' or (margin .. code_line)) })
    end
  end
  while #lines < height do
    push_line({ seg('') })
  end

  api.nvim_set_option_value('modifiable', true, { buf = buf })
  api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  for _, mark in ipairs(marks) do
    api.nvim_buf_set_extmark(buf, ns, mark.row, mark.start_col, {
      end_col = mark.end_col,
      hl_group = mark.hl,
    })
  end
  api.nvim_set_option_value('modifiable', false, { buf = buf })

  api.nvim_win_set_cursor(win, { sample_row, sample_col })
  state.stage_info = {
    sample_row = sample_row,
    sample_col = sample_col,
    header_lines = header_count,
    height = height,
    width = width,
  }
end

function M.create(state)
  vim.cmd('tabnew')
  local win = api.nvim_get_current_win()
  local tab = api.nvim_get_current_tabpage()
  local initial_buf = api.nvim_get_current_buf()

  local buf = api.nvim_create_buf(false, true)
  state.stage_win = win
  state.stage_tab = tab
  state.stage_buf = buf

  api.nvim_win_set_buf(win, buf)
  if initial_buf ~= buf and api.nvim_buf_is_valid(initial_buf) then
    pcall(api.nvim_buf_delete, initial_buf, { force = true })
  end

  local function set_buf_opt(name, value)
    api.nvim_set_option_value(name, value, { buf = buf })
  end
  set_buf_opt('buftype', 'nofile')
  set_buf_opt('bufhidden', 'wipe')
  set_buf_opt('swapfile', false)
  set_buf_opt('buflisted', false)
  set_buf_opt('modifiable', true)
  set_buf_opt('filetype', 'blink-preview')

  local function set_win_opt(name, value)
    api.nvim_set_option_value(name, value, { win = win })
  end
  set_win_opt('number', false)
  set_win_opt('relativenumber', false)
  set_win_opt('signcolumn', 'no')
  set_win_opt('foldcolumn', '0')
  set_win_opt('list', false)
  set_win_opt('wrap', false)
  set_win_opt('cursorline', false)
  set_win_opt('spell', false)
  set_win_opt('virtualedit', 'onemore')
  set_win_opt('statusline', '%#Title# blink_preview.nvim %#Normal#')
  pcall(set_win_opt, 'winfixbuf', true)

  bridge.set_stage_window(win)
  M.render(state)
end

local function close_config_float(state)
  local win = state.config_win
  local buf = state.config_buf
  state.config_win = nil
  state.config_buf = nil
  if win and api.nvim_win_is_valid(win) then
    pcall(api.nvim_win_close, win, true)
  end
  if buf and api.nvim_buf_is_valid(buf) then
    pcall(api.nvim_buf_delete, buf, { force = true })
  end
end

function M.close_config(state)
  close_config_float(state)
end

function M.is_config_open(state)
  return state.config_win ~= nil and api.nvim_win_is_valid(state.config_win)
end

local function config_lines(snippet)
  local lines = vim.split(snippet, '\n', { plain = true })
  while #lines > 1 and lines[#lines] == '' do
    table.remove(lines)
  end
  local max_width = 0
  for _, line in ipairs(lines) do
    max_width = math.max(max_width, api.nvim_strwidth(line))
  end
  return lines, max_width
end

local function config_dimensions(lines, max_width)
  local width = math.min(math.max(max_width + 2, 54), math.max(20, vim.o.columns - 4))
  local height = math.min(#lines, math.max(3, vim.o.lines - 6))
  return width, height
end

local function set_config_lines(state, opts)
  local lines, max_width = config_lines(opts.snippet)
  local width, height = config_dimensions(lines, max_width)
  local buf = state.config_buf
  local win = state.config_win
  api.nvim_set_option_value('modifiable', true, { buf = buf })
  api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  api.nvim_set_option_value('modifiable', false, { buf = buf })
  api.nvim_win_set_config(win, {
    relative = 'editor',
    width = width,
    height = height,
    row = math.max(0, math.floor((vim.o.lines - height) / 2) - 1),
    col = math.max(0, math.floor((vim.o.columns - width) / 2)),
  })
end

--- Toggle the floating window that shows the equivalent blink.cmp config.
--- `opts`: { snippet = string, on_yank = fun() }
function M.toggle_config(state, opts)
  if M.is_config_open(state) then
    close_config_float(state)
    return false
  end

  local lines, max_width = config_lines(opts.snippet)
  local width, height = config_dimensions(lines, max_width)
  local buf = api.nvim_create_buf(false, true)
  api.nvim_set_option_value('buftype', 'nofile', { buf = buf })
  api.nvim_set_option_value('bufhidden', 'wipe', { buf = buf })
  api.nvim_set_option_value('swapfile', false, { buf = buf })
  api.nvim_set_option_value('modifiable', false, { buf = buf })

  local win = api.nvim_open_win(buf, true, {
    relative = 'editor',
    width = width,
    height = height,
    row = math.max(0, math.floor((vim.o.lines - height) / 2) - 1),
    col = math.max(0, math.floor((vim.o.columns - width) / 2)),
    style = 'minimal',
    border = 'rounded',
    title = ' blink.cmp config ',
    title_pos = 'center',
    footer = ' y yank  ·  c / Esc / q close ',
    footer_pos = 'center',
    zindex = 2000,
  })
  state.config_win = win
  state.config_buf = buf

  local function set_win_opt(name, value)
    api.nvim_set_option_value(name, value, { win = win })
  end
  set_win_opt('wrap', true)
  set_win_opt('linebreak', true)
  set_win_opt('winblend', 0)
  set_win_opt('number', false)
  set_win_opt('relativenumber', false)
  set_win_opt('signcolumn', 'no')
  set_win_opt('foldcolumn', '0')
  set_win_opt('cursorline', false)
  set_win_opt('winhighlight', 'Normal:Normal,FloatBorder:FloatBorder,FloatTitle:Title,FloatFooter:Comment')

  set_config_lines(state, opts)
  api.nvim_set_option_value('filetype', 'lua', { buf = buf })

  local function map(lhs, fn)
    vim.keymap.set('n', lhs, fn, { buffer = buf, nowait = true, silent = true })
  end
  local close = function()
    close_config_float(state)
  end
  map('q', close)
  map('<Esc>', close)
  map('c', close)
  map('y', function()
    if opts.on_yank then
      opts.on_yank()
    end
  end)

  return true
end

function M.update_config(state, opts)
  if not M.is_config_open(state) or not state.config_buf or not api.nvim_buf_is_valid(state.config_buf) then
    return
  end
  set_config_lines(state, opts)
end

function M.destroy(state)
  close_config_float(state)

  local tab = state.stage_tab
  local win = state.stage_win
  local buf = state.stage_buf

  if win and api.nvim_win_is_valid(win) then
    local ok = pcall(api.nvim_win_close, win, true)
    if not ok and tab and api.nvim_tabpage_is_valid(tab) then
      pcall(function()
        vim.cmd('tabclose ' .. api.nvim_tabpage_get_number(tab))
      end)
    end
  elseif tab and api.nvim_tabpage_is_valid(tab) then
    pcall(function()
      vim.cmd('tabclose ' .. api.nvim_tabpage_get_number(tab))
    end)
  end

  if buf and api.nvim_buf_is_valid(buf) then
    pcall(api.nvim_buf_delete, buf, { force = true })
  end

  state.stage_tab = nil
  state.stage_win = nil
  state.stage_buf = nil
  state.stage_info = nil
end

return M
