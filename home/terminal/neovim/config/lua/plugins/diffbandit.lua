-- DiffBandit -- diff viewer that keeps both sides in their natural shape and
-- draws the changes as connectors in a middle gutter (IntelliJ style), plus
-- Git log / branches / stashes / PR review views under `:DiffBandit <sub>`.
-- Lives next to Diffview rather than replacing it: Diffview keeps <leader>gd
-- and friends, DiffBandit gets the capital-letter keys below.
--
-- Three defaults are moved because they clash with this config:
--   * <Space> (stage / amend toggle) is the leader key, so it would wait for
--     the key timeout and fight which-key. Staging is `-` instead.
--   * ]d / [d (align panes to bottom / top) are the LSP diagnostic jumps in
--     every buffer with a language server, which the editable right pane is.
--     Aligning is ]D / [D instead.
--
-- Runs as pure Lua. The optional prebuilt Rust core
-- (`build = ':DiffBandit native install'`) is left out on purpose: it is an
-- unpinned binary download, and the plugin works without it.

return {
  'CoreyKaylor/diffbandit.nvim',
  cmd = { 'DiffBandit', 'DiffBanditLaunch' },
  keys = {
    { '<leader>gD', '<cmd>DiffBandit git<CR>', desc = 'DiffBandit: changed files' },
    -- The log is where commits are browsed: <CR> reviews one, ]r / [r walk on.
    { '<leader>gL', '<cmd>DiffBandit log<CR>', desc = 'DiffBandit: commit log' },
    -- This branch against the remote default branch, from their merge base
    -- (the DiffBandit twin of Diffview's <leader>gm).
    { '<leader>gM', '<cmd>DiffBandit git --rev origin/HEAD...HEAD<CR>', desc = 'DiffBandit: branch vs main' },
    -- GitHub pull requests: browse and review. Needs an authenticated `gh`.
    { '<leader>gP', '<cmd>DiffBandit pr<CR>', desc = 'DiffBandit: pull requests' },
    { '<leader>gB', '<cmd>DiffBandit<CR>', desc = 'DiffBandit: Git menu' },
  },
  opts = {
    navigation = {
      document_keys = { top = '[D', bottom = ']D' },
    },
    actions = {
      keys = { toggle_stage = '-' },
    },
    git = {
      panel = {
        keys = { toggle_stage = '-', toggle_amend = '-' },
      },
    },
  },
}
