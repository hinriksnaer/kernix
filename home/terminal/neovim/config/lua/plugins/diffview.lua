-- Diffview -- side-by-side diffs, file history, branch comparison
-- The changes (file) panel is shown by default; toggle it with <leader>gc
-- (or diffview's own <leader>b from inside the view).

local function toggle_diffview()
  local lib = require 'diffview.lib'
  if lib.get_current_view() then
    vim.cmd 'DiffviewClose'
  else
    vim.cmd 'DiffviewOpen'
  end
end

return {
  'sindrets/diffview.nvim',
  cmd = { 'DiffviewOpen', 'DiffviewClose', 'DiffviewFileHistory', 'DiffviewToggleFiles' },
  keys = {
    { '<leader>gd', toggle_diffview, desc = 'Toggle diff view' },
    { '<leader>gc', '<cmd>DiffviewToggleFiles<CR>', desc = 'Toggle changes panel' },
    { '<leader>gh', '<cmd>DiffviewFileHistory %<CR>', desc = 'File history' },
    { '<leader>gH', '<cmd>DiffviewFileHistory<CR>', desc = 'Repo history' },
    -- PR review: this branch against the remote default branch. For a stacked
    -- branch, diff against its parent instead: `:DiffviewOpen parent...HEAD`.
    { '<leader>gm', '<cmd>DiffviewOpen origin/HEAD...HEAD<CR>', desc = 'Diff branch vs main' },
    { '<leader>gl', '<cmd>DiffviewFileHistory --range=origin/HEAD...HEAD<CR>', desc = 'Branch commits' },
  },
  opts = {
    enhanced_diff_hl = true,
    view = {
      default = {
        layout = 'diff2_horizontal',
        disable_diagnostics = true,
        winbar_info = true,
      },
      merge_tool = {
        layout = 'diff3_mixed',
        disable_diagnostics = true,
        winbar_info = true,
      },
      file_history = {
        layout = 'diff2_horizontal',
        disable_diagnostics = true,
        winbar_info = true,
      },
    },
    hooks = {
      diff_buf_win_enter = function(_, winid)
        -- Open all diff folds so the full file is shown instead of squeezed
        -- hunks. Use zM in a diff window to squeeze, zR to expand again.
        vim.wo[winid].foldlevel = 99
      end,
      diff_buf_read = function()
        -- Reduce visual clutter in diff buffers
        vim.opt_local.wrap = false
        vim.opt_local.list = false
        vim.opt_local.colorcolumn = {}
        vim.opt_local.relativenumber = false
        vim.opt_local.cursorline = false
      end,
    },
  },
}
