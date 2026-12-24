# ECA (Editor Code Assistant) -- global config, shared by every project.
# ECA itself runs inside Emacs: the package, the server binary and the
# keybindings are set up in home/terminal/emacs. This module only owns
# ~/.config/eca/config.json. A project's own .eca/config.json is merged on
# top of it.
#
# Auth is not configured here. The Claude subscription login is a one-time
# manual `/login' in the chat (pick anthropic); ECA stores it in
# ~/.cache/eca, outside the Nix store and outside this repo.
#
# config.json is an immutable HM symlink, like ~/.codex/config.toml: edit
# this module rather than the file. Two things follow from that:
#   - a `/login' that saves an API key into the global config cannot write
#     it (the OAuth login above is unaffected);
#   - settings for one machine only go in ~/.config/eca/config.local.json,
#     which is not managed here. ECA merges it last, so it overrides both
#     this file and a project's config. A missing file is skipped.
# Only config.json is linked, so the rest of ~/.config/eca (AGENTS.md,
# rules/, skills/, commands/) stays writable.
#
# The shell ECA runs its shell_command and git tools with is a wrapper
# (eca-shell.sh): it runs each command as bash would and also streams it to
# the user's Emacs, which shows it live in a window of its own, so the user
# sees every command as it runs. It falls back to plain bash when no Emacs
# answers. ECA reads the config when it starts: `SPC e R' after a rebuild.
{
  pkgs,
  lib,
  ...
}: let
  kernixEcaShell = pkgs.writeShellApplication {
    name = "kernix-eca-shell";
    runtimeInputs = [pkgs.coreutils pkgs.findutils];
    text = builtins.readFile ./eca-shell.sh;
  };
in {
  xdg.configFile."eca/config.json".source = (pkgs.formats.json {}).generate "eca-config.json" {
    "$schema" = "https://eca.dev/config.json";

    extraConfigs = ["~/.config/eca/config.local.json"];

    # NixOS/Home Manager option and package search. Started with every ECA
    # session, in any project, so it runs the store path pinned by
    # flake.lock rather than `nix run github:utensils/mcp-nixos`, which
    # would hit the network on start.
    mcpServers.nixos.command = lib.getExe pkgs.mcp-nixos;

    toolCall.shellCommand = {
      path = lib.getExe kernixEcaShell;
      args = ["-c"];
    };
  };
}
