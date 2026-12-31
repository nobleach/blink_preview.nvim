if vim.g.loaded_blink_preview then
  return
end
vim.g.loaded_blink_preview = true

local subcommands = {
  'open',
  'close',
  'next',
  'prev',
  'yank',
  'config',
}

vim.api.nvim_create_user_command('BlinkPreview', function(cmd)
  local ok, preview = pcall(require, 'blink_preview')
  if not ok then
    vim.notify('blink_preview: ' .. tostring(preview), vim.log.levels.ERROR)
    return
  end

  local arg = cmd.fargs[1]
  if arg == nil then
    preview.toggle()
  elseif arg == 'open' then
    preview.open()
  elseif arg == 'close' then
    preview.close()
  elseif arg == 'next' then
    preview.next_preset()
  elseif arg == 'prev' then
    preview.prev_preset()
  elseif arg == 'yank' then
    preview.yank_config()
  elseif arg == 'config' then
    preview.toggle_config()
  elseif tonumber(arg) then
    preview.jump_preset(tonumber(arg))
  else
    vim.notify(
      "blink_preview: unknown argument '" .. tostring(arg) .. "' (use open, close, next, prev, yank, config, or a preset number)",
      vim.log.levels.ERROR
    )
  end
end, {
  nargs = '?',
  desc = 'Preview blink.cmp popup window styles',
  complete = function(arg_lead)
    return vim.tbl_filter(function(item)
      return vim.startswith(item, arg_lead)
    end, subcommands)
  end,
})
