# Claude Code -- Anthropic's coding agent, with its user configuration
# generated here by Home Manager's `programs.claude-code`.
#
# ~/.claude/settings.json is an immutable HM symlink, like
# ~/.codex/config.toml: every machine gets the same settings from this
# module, and nothing Claude Code writes can drift from it. Three things
# follow from that:
#   - a setting changed from inside Claude Code (`/model', `/theme',
#     `/config') lasts for that session only. To keep it, put it in
#     `settings' below.
#   - "don't ask again" permission answers are unaffected: Claude Code saves
#     those per project, in .claude/settings.local.json.
#   - an existing hand-written ~/.claude/settings.json is in the way the
#     first time. NixOS hosts move it to settings.json.hm-backup; on a
#     standalone Home Manager host run `kernix rebuild -b hm-backup' once.
# Login and run-time state are not configuration and stay writable and out
# of this repo: ~/.claude/.credentials.json, ~/.claude.json, sessions,
# history, plugins.
#
# The package is the llm-agents.nix build, not nixpkgs', so it follows
# upstream releases through flake.lock.
#
# Hooks are how Claude Code is tied to the user's Emacs, instead of telling
# the model to do it in AGENTS.md: after each file edit Claude Code itself
# runs follow-edit.sh, which shows the file in Emacs at the change. The hook
# is `async', so a slow or absent Emacs never holds the agent up.
#
# With kernix.agents.claude.gateway.enable the EnMaaS gateway URL and an
# apiKeyHelper are part of the settings. They are gated because a custom
# base URL or an API key helper outranks the OAuth login -- which is what
# makes `claude' ignore the subscription and disables claude.ai connectors.
# The helper calls rbw when Claude Code needs the key, so the key never
# reaches the Nix store. The model is only pinned with the gateway off: the
# gateway has its own model names and discovers them at run time.
{
  pkgs,
  lib,
  host,
  ...
}: let
  gateway = host.agents.claude.gateway;

  followEdit = pkgs.writeShellApplication {
    name = "kernix-agent-follow-edit";
    runtimeInputs = [pkgs.jq pkgs.coreutils];
    text = builtins.readFile ./follow-edit.sh;
  };
in {
  programs.claude-code = {
    enable = true;
    package = pkgs.inputs'.llm-agents.claude-code;

    settings = lib.mkMerge [
      {
        theme = "dark";
        # The fullscreen renderer: the one that does not flicker in Emacs'
        # vterm, where Claude Code runs as a side window
        # (home/terminal/emacs/doom/config.el).
        tui = "fullscreen";

        hooks.PostToolUse = [
          {
            matcher = "Edit|MultiEdit|Write|NotebookEdit";
            hooks = [
              {
                type = "command";
                command = lib.getExe followEdit;
                async = true;
                timeout = 10;
              }
            ];
          }
        ];
      }

      (lib.mkIf (!gateway.enable) {
        model = "fable";
      })

      (lib.mkIf gateway.enable {
        apiKeyHelper = "${pkgs.rbw}/bin/rbw get ${gateway.keyItem}";
        env = {
          ANTHROPIC_BASE_URL = gateway.url;
          CLAUDE_CODE_ENABLE_GATEWAY_MODEL_DISCOVERY = "1";
        };
      })
    ];
  };
}
