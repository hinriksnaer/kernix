-- Satellite -- scrollbar on the right edge of each window showing where the
-- viewport sits in the file, with marks for git hunks (via gitsigns),
-- diagnostics, search hits and marks. Defaults throughout, plus one custom
-- handler (config/satellite-diff.lua) that marks changes in diff-mode
-- windows such as diffview, which gitsigns does not cover.
return {
  'lewis6991/satellite.nvim',
  event = 'VeryLazy',
  config = function()
    require('satellite.handlers').register(require 'config.satellite-diff')
    require('satellite').setup {}
  end,
}
