# Home Manager side of the Deck host: everything a handheld with no keyboard
# needs on top of the shared Hyprland desktop. Imported from ./default.nix.
#
#   - on-screen keyboard (wvkbd), toggled from a waybar button
#   - back-button bindings (./bindings): L4 / L5 held = Super / Shift
#     held, R5 toggles the on-screen keyboard
#   - Super+G returns to Steam (game) mode
#   - Claude Code Remote Control serving ~/kernix from boot
#
# The Hyprland side is ./hyprland.lua, deployed as ~/.config/hypr/host.lua,
# which the shared entry point loads when present.
{
  lib,
  pkgs,
  ...
}: let
  # wvkbd toggles its visibility on SIGRTMIN.
  oskToggle = pkgs.writeShellScriptBin "kernix-osk-toggle" ''
    exec pkill -RTMIN -x wvkbd-mobintl
  '';

  # Jovian's SDDM logs straight back into the Steam Deck UI when the desktop
  # session ends, so "Steam mode" is simply ending the Hyprland session.
  steamMode = pkgs.writeShellScriptBin "kernix-steam-mode" ''
    exec uwsm stop
  '';
in {
  imports = [./bindings];

  home.packages = [pkgs.wvkbd oskToggle steamMode];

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
    modules-right = lib.mkBefore ["custom/osk"];
    "custom/osk" = {
      format = "<span size='large'> 󰌌 </span>";
      tooltip-format = "On-screen keyboard";
      on-click = "kernix-osk-toggle";
    };
  };
}
