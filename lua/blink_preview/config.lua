local M = {}

M.defaults = {
  keymaps = {
    next_preset = '<Tab>',
    prev_preset = '<S-Tab>',
    menu_border = 'b',
    doc_border = 'B',
    menu_direction = 'd',
    doc_side = 'D',
    layout = 'l',
    max_height = 'm',
    winblend = 'w',
    scrollbar = 'x',
    docs = 's',
    signature = 'S',
    select_next = 'j',
    select_prev = 'k',
    config = 'c',
    yank = 'y',
    quit = { 'q', '<Esc>' },
  },
}

--- Merge user options with defaults. A keymap action may be set to `false` to
--- disable that mapping.
function M.setup(opts)
  opts = opts or {}
  local merged = vim.tbl_deep_extend('force', {}, M.defaults, opts)
  return merged
end

return M
