-- Satellite handler: marks for diff-mode windows (`:diffthis`, diffview).
--
-- Satellite's git marks come from gitsigns, which only knows about the
-- working tree. This handler reads Neovim's own diff highlighting instead,
-- so the scrollbar shows where the changes are in any window with 'diff'
-- set -- including both panes of a diffview comparison.
--
-- Registered from plugins/satellite.lua. See satellite.nvim's HANDLERS.md.

local api = vim.api
local util = require 'satellite.util'

local handler = { name = 'diffmode' }

local config = {
  enable = true,
  overlap = false,
  priority = 25,
  signs = { add = '│', change = '│', delete = '-' },
}

-- Per-window classification cache: the scrollbar refreshes on every scroll,
-- but the diff only changes when a buffer or the diff itself changes.
local cache = {} --- @type table<integer, {key: string, hunks: {s: integer, e: integer, kind: string}[]}>

local function setup_hl()
  for kind, fallback in pairs { Add = 'Added', Change = 'Changed', Delete = 'Removed' } do
    local target = vim.fn.hlexists('GitSigns' .. kind) == 1 and ('GitSigns' .. kind) or fallback
    api.nvim_set_hl(0, 'SatelliteDiffMode' .. kind, { default = true, link = target })
  end
end

function handler.setup(config0, update)
  config = vim.tbl_deep_extend('force', config, config0)
  handler.config = config

  local group = api.nvim_create_augroup('satellite_diffmode', {})
  api.nvim_create_autocmd('ColorScheme', { group = group, callback = setup_hl })
  setup_hl()

  api.nvim_create_autocmd({ 'DiffUpdated', 'BufWinEnter' }, {
    group = group,
    callback = function()
      cache = {}
      update()
    end,
  })
  api.nvim_create_autocmd('OptionSet', {
    group = group,
    pattern = 'diff',
    callback = function()
      cache = {}
      update()
    end,
  })
  api.nvim_create_autocmd('WinClosed', {
    group = group,
    callback = function(ev)
      cache[tonumber(ev.match)] = nil
    end,
  })
end

--- Runs of changed lines in `winid`, as {s, e, kind} with 1-based lines.
local function diff_hunks(bufnr, winid)
  -- In diffview's "old" pane added lines are really the removed ones; it
  -- recolours them through 'winhighlight', so follow that.
  local add_kind = vim.wo[winid].winhighlight:find 'DiffAdd:DiffviewDiffAddAsDelete' and 'delete' or 'add'
  local kinds = { DiffAdd = add_kind, DiffChange = 'change', DiffText = 'change', DiffTextAdd = 'change' }

  local hunks = {}
  api.nvim_win_call(winid, function()
    local cur
    for lnum = 1, api.nvim_buf_line_count(bufnr) do
      local kind = kinds[vim.fn.synIDattr(vim.fn.diff_hlID(lnum, 1), 'name')]
      if cur and cur.kind == kind then
        cur.e = lnum
      else
        cur = kind and { s = lnum, e = lnum, kind = kind } or nil
        hunks[#hunks + 1] = cur
      end
      -- Filler above this line: lines that exist only on the other side.
      if not kind and vim.fn.diff_filler(lnum) > 0 then
        hunks[#hunks + 1] = { s = lnum, e = lnum, kind = 'delete' }
      end
    end
  end)
  return hunks
end

function handler.update(bufnr, winid)
  if not api.nvim_win_is_valid(winid) or not vim.wo[winid].diff then
    return {}
  end

  local key = bufnr .. ':' .. api.nvim_buf_get_changedtick(bufnr) .. ':' .. vim.wo[winid].winhighlight
  local entry = cache[winid]
  if not entry or entry.key ~= key then
    entry = { key = key, hunks = diff_hunks(bufnr, winid) }
    cache[winid] = entry
  end

  local marks = {}
  for _, hunk in ipairs(entry.hunks) do
    local hl = 'SatelliteDiffMode' .. hunk.kind:sub(1, 1):upper() .. hunk.kind:sub(2)
    local symbol = config.signs[hunk.kind] or '│'
    for pos = util.row_to_barpos(winid, hunk.s - 1), util.row_to_barpos(winid, hunk.e - 1) do
      marks[#marks + 1] = { pos = pos, symbol = symbol, highlight = hl }
    end
  end
  return marks
end

return handler
