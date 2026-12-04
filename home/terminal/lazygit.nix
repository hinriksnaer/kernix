# Lazygit -- terminal UI for git.
{...}: {
  programs.lazygit = {
    enable = true;

    # Diff rendering: two delta views, toggled with `|` (lazygit's built-in
    # cycleDiffRenderers; `\` cycles back). Unified is the default and the
    # choice sticks for the session. Stock commands from lazygit's
    # Custom_DiffRenderers docs; styling comes from delta's own git config
    # (programs.delta in git.nix). For real two-pane review use diffview in
    # neovim (<leader>gd / gm / gl). The staging view always uses lazygit's
    # own plain diff.
    settings.git.diffRenderers = [
      {
        name = "unified";
        command = "delta --{{colorScheme}} --paging=never";
      }
      {
        name = "side-by-side";
        command = "delta --{{colorScheme}} --paging=never --side-by-side";
      }
    ];

    # `X` in the commit-files panel (enter on a commit, or on a range of
    # commits selected with `v`): open the selected file -- or directory --
    # in neovim's diffview as a real two-pane diff of exactly those commits.
    # Quit neovim (:qa) to return to lazygit.
    settings.customCommands = [
      {
        key = "X";
        context = "commitFiles";
        description = "Open in neovim diffview";
        output = "terminal";
        command = ''nvim -c "DiffviewOpen {{.SelectedCommitRange.From}}^..{{.SelectedCommitRange.To}} -- {{.SelectedPath}}"'';
      }
    ];

    # <tab> toggles focus between the current side panel and the main
    # (diff) view, like `0` there and <esc> back. Not from the top-level
    # commits panel, where lazygit gives <tab>-as-return priority: use `0`.
    # To free <tab>: side panels are cycled with h/l or arrows only, and
    # "switch diff pane" (staged/unstaged) moves to <shift+tab>.
    settings.keybinding.universal = {
      focusMainView = ["0" "<tab>"];
      return = ["<esc>" "<tab>"];
      nextBlock = ["<right>" "l"];
      togglePanel = "<backtab>";
    };

    # Copy via OSC52 so yanks (hashes, branch names, diffs) land in the
    # clipboard of the terminal you are sitting at, even over SSH. Works
    # inside tmux without passthrough because tmux has `set-clipboard on`
    # (tmux/keybinds.conf) and forwards the sequence itself.
    settings.os.copyToClipboardCmd = ''printf "\033]52;c;$(printf '%s' {{text}} | base64 -w 0)\a" > /dev/tty'';

    # No release-note popups on startup.
    settings.disableStartupPopups = true;

    settings.gui = {
      nerdFontsVersion = "3";
      # Stacked branches: show how far each branch is ahead of / behind its
      # base (main) in the branches panel.
      showDivergenceFromBaseBranch = "arrowAndNumber";
      # Reclaim the bottom-left panel.
      showRandomTip = false;
      showCommandLog = false;
      theme = {
        activeBorderColor = ["#1BC5C9" "bold"];
        inactiveBorderColor = ["#3D4555"];
        searchingActiveBorderColor = ["#FF6A1F" "bold"];
        optionsTextColor = ["#1BC5C9"];
        selectedLineBgColor = ["#272A34"];
        selectedRangeBgColor = ["#272A34"];
        cherryPickedCommitBgColor = ["#FF6A1F"];
        cherryPickedCommitFgColor = ["#0F1016"];
        unstagedChangesColor = ["#FF6A1F"];
        defaultFgColor = ["#E2E6F1"];
      };
    };
  };
}
