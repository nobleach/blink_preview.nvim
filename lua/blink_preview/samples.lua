--- Sample buffer content, completion items, and signature help used by the preview.
local M = {}

--- Code around the sample line. The cursor is placed at the end of
--- `sample_line`, with the keyword being `re`.
M.before_sample = {
  'local M = {}',
  '',
  'function M.summary(items)',
}
M.sample_line = '  local total = re'
M.after_sample = {
  '  return total',
  'end',
  '',
  'return M',
}

local function docs(kind, value)
  return { kind = kind, value = value }
end

--- Fake completion items matching the query `re`. Source ids are deliberately
--- unique so blink.cmp's `sources.resolve` never calls a real provider.
function M.items()
  return {
    {
      label = 'read_file',
      kind = 3, -- Function
      labelDetails = { detail = '(path, opts)', description = 'io' },
      detail = 'io.read_file(path, opts)',
      documentation = docs(
        'markdown',
        table.concat({
          'Reads **path** and returns its lines.',
          '',
          '```lua',
          "local lines = read_file('notes.txt')",
          '```',
          '',
          '- `path` -- file to read',
          '- `opts.lines` -- split lines',
        }, '\n')
      ),
      source_id = 'blink_preview_io',
      source_name = 'Lua',
      cursor_column = 0,
      score = 0,
    },
    {
      label = 'render',
      kind = 3, -- Function
      labelDetails = { detail = '(opts)', description = 'blink_preview' },
      detail = 'blink_preview.render(opts)',
      documentation = docs(
        'markdown',
        table.concat({
          'Opens or refreshes the preview.',
          '',
          'All popups are real **blink.cmp**',
          'windows using your own config.',
        }, '\n')
      ),
      source_id = 'blink_preview_core',
      source_name = 'Preview',
      cursor_column = 0,
      score = 0,
    },
    {
      label = 'resolve',
      kind = 3, -- Function
      labelDetails = { detail = '(path, base)', description = 'path' },
      detail = 'path.resolve(path, base)',
      documentation = docs(
        'markdown',
        table.concat({
          'Resolves **path** against `base`.',
          '',
          '```lua',
          "resolve('./notes.txt', cwd)",
          '```',
        }, '\n')
      ),
      source_id = 'blink_preview_path',
      source_name = 'Path',
      cursor_column = 0,
      score = 0,
    },
    {
      label = 'require',
      kind = 15, -- Snippet
      labelDetails = { detail = '(module)', description = 'snippets' },
      detail = "require('module')",
      documentation = docs(
        'markdown',
        table.concat({
          'Snippet: require a Lua module.',
          '',
          '```lua',
          "local ${1:module} = require('${1:module}')",
          '```',
        }, '\n')
      ),
      source_id = 'blink_preview_snippets',
      source_name = 'Snippets',
      cursor_column = 0,
      score = 0,
    },
    {
      label = 'remote_ref',
      kind = 6, -- Variable
      labelDetails = { description = 'git' },
      detail = 'git.remote_ref(name)',
      documentation = docs(
        'markdown',
        table.concat({
          'Returns the commit hash for a',
          'remote-tracking ref, or `nil`.',
          '',
          '- `name` -- e.g. `origin/main`',
        }, '\n')
      ),
      source_id = 'blink_preview_git',
      source_name = 'Git',
      cursor_column = 0,
      score = 0,
    },
    {
      label = 'registry',
      kind = 5, -- Field
      labelDetails = { description = 'lua' },
      detail = 'package.registry',
      documentation = docs(
        'markdown',
        table.concat({
          'Loaded package metadata,',
          'indexed by module name.',
          '',
          '```lua',
          "local meta = package.registry['x']",
          '```',
        }, '\n')
      ),
      source_id = 'blink_preview_lua',
      source_name = 'Lua',
      cursor_column = 0,
      score = 0,
    },
    {
      label = 'reload',
      kind = 2, -- Method
      labelDetails = { detail = '(provider?)', description = 'blink.cmp' },
      detail = 'blink.cmp.reload(provider?)',
      documentation = docs(
        'markdown',
        table.concat({
          'Reloads one provider, or all',
          'providers when omitted.',
          '',
          '```lua',
          "require('blink.cmp').reload('lsp')",
          '```',
        }, '\n')
      ),
      source_id = 'blink_preview_blink',
      source_name = 'blink.cmp',
      cursor_column = 0,
      score = 0,
    },
    {
      label = 'return',
      kind = 14, -- Keyword
      labelDetails = { description = 'lua' },
      detail = 'return [expression]',
      documentation = docs('markdown', 'Returns from the current function.'),
      source_id = 'blink_preview_lua',
      source_name = 'Lua',
      cursor_column = 0,
      score = 0,
    },
  }
end

local context_id = 0

--- Build a real blink.cmp completion context for the current buffer/cursor.
function M.make_context(context_module)
  context_id = context_id + 1
  return context_module.new({
    id = 900000000 + context_id,
    providers = {},
    initial_trigger_kind = 1, -- CompletionTriggerKind.Invoked
    trigger_kind = 1,
  })
end

--- Fake signature help shown when the signature window preview is enabled.
function M.signature_help()
  return {
    signatures = {
      {
        label = 'read_file(path: string, opts?: { lines?: boolean, encoding?: string }): string[]',
        documentation = {
          kind = 'markdown',
          value = 'Read a file from disk and return its lines.',
        },
        parameters = {
          { label = 'path: string', documentation = 'Path to the file.' },
          {
            label = 'opts?: { lines?: boolean, encoding?: string }',
            documentation = 'Optional read options.',
          },
        },
      },
    },
    activeSignature = 0,
    activeParameter = 1,
  }
end

return M
