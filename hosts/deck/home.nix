# Home Manager side of the Deck host: everything a handheld with no keyboard
# needs on top of the shared Hyprland desktop. home/default.nix imports a
# host's home.nix automatically, so nothing references this file by name.
#
#   - on-screen keyboard (wvkbd), toggled from a waybar button
#   - back-button bindings (./bindings): L4 / L5 held = Super / Shift
#     held, R5 toggles the on-screen keyboard
#   - Super+G returns to Steam (game) mode
#   - an external display (TV, dock) replaces the built-in panel while it is
#     connected (./hyprland.lua)
#   - Claude Code Remote Control serving ~/kernix from boot
#
# The Hyprland side is ./hyprland.lua, deployed as ~/.config/hypr/host.lua,
# which the shared entry point loads when present.
{
  lib,
  pkgs,
  ...
}: let
  # The on-screen keyboard, Latin layers only. Extra arguments are passed on
  # (./hyprland.lua starts it with --hidden).
  osk = pkgs.writeShellScriptBin "kernix-osk" ''
    exec ${pkgs.wvkbd}/bin/wvkbd-mobintl -L 300 -l full,special,emoji,nav \
      --landscape-layers landscape,landscapespecial,emoji,nav "$@"
  '';

  # wvkbd toggles its visibility on SIGRTMIN. It exits when the display it is
  # on goes away (dock unplugged), so start it again, visible, if it is gone.
  oskToggle = pkgs.writeShellScriptBin "kernix-osk-toggle" ''
    pkill -RTMIN -x wvkbd-mobintl || exec ${osk}/bin/kernix-osk
  '';

  # Jovian's SDDM logs straight back into the Steam Deck UI when the desktop
  # session ends, so "Steam mode" is simply ending the Hyprland session.
  steamMode = pkgs.writeShellScriptBin "kernix-steam-mode" ''
    exec uwsm stop
  '';
in {
  imports = [./bindings];

  home.packages = [pkgs.wvkbd osk oskToggle steamMode];

  xdg.configFile."hypr/host.lua".source = ./hyprland.lua;

  # Serve ~/kernix to claude.ai/code and the phone app without first opening
  # a terminal in desktop mode. A user unit, so it runs in game mode too;
  # lingering (./default.nix) starts it at boot and keeps it alive across
  # game mode <-> desktop switches. Needs a one-time `claude` login on the
  # device. The login shell gives sessions the same PATH as a terminal.
  systemd.user.services.claude-remote-control = {
    Unit.Description = "Claude Code Remote Control (kernix)";
    Service = {
      WorkingDirectory = "%h/kernix";
      ExecStart = "${pkgs.zsh}/bin/zsh -lc 'exec claude remote-control'";
      Restart = "always";
      RestartSec = 10;
    };
    Install.WantedBy = ["default.target"];
  };

  programs.waybar.settings.mainBar = {
    # The shared bar is pinned to the primary monitor. Here only one display
    # is on at a time (./hyprland.lua), so follow whichever that is.
    output = lib.mkForce null;
    modules-right = lib.mkBefore ["custom/osk"];
    "custom/osk" = {
      format = "<span size='large'> 󰌌 </span>";
      tooltip-format = "On-screen keyboard";
      on-click = "kernix-osk-toggle";
    };
  };
}
