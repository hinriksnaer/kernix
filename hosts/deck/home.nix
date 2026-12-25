# Home Manager side of the Deck host: everything a handheld with no keyboard
# needs on top of the shared Hyprland desktop. home/default.nix imports a
# host's home.nix automatically, so nothing references this file by name.
#
#   - on-screen keyboard (wvkbd), toggled from a waybar button
#   - Steam in the background: its Desktop Layout owns the controllers
#     (mouse, clicks, back buttons) with the layout in ./steam-input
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
  # wvkbd's layout chooser (Compose, then the layer key or space) offers
  # every script regardless of the -l list, and a stray tap there leaves the
  # keyboard typing Cyrillic. Point those entries at the Latin layout instead;
  # removing them changes the chooser's shape and crashes wvkbd when drawn.
  wvkbd = pkgs.wvkbd.overrideAttrs (old: {
    postPatch =
      (old.postPatch or "")
      + ''
        sed -i -E '/Layout, 0, &layouts\[(Cyrillic|Greek|Arabic|Persian|Georgian|Hebrew)\]/ s/\{"[^"]*", "[^"]*", (.*)&layouts\[[A-Za-z]+\]/{"Abc", "Abc", \1\&layouts[Full]/' layout.mobintl.h
      '';
  });

  # The on-screen keyboard, Latin layers only. Extra arguments are passed on
  # (./hyprland.lua starts it with --hidden).
  osk = pkgs.writeShellScriptBin "kernix-osk" ''
    exec ${wvkbd}/bin/wvkbd-mobintl -L 300 -l full,special,emoji,nav \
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

  # Steam for the desktop session. While it runs, Steam Input replaces the
  # controllers' built-in mouse with its Desktop Layout, which only reaches
  # Wayland windows through the extest shim. The shim is loaded here, per
  # launch, because system-wide it crashes gamescope in game mode (see
  # ./default.nix). Both builds are listed: Steam has 32- and 64-bit parts.
  # Selects ./steam-input/desktop.vdf as Steam's Desktop Layout for the Deck
  # and the Steam Controller. See the script for how Steam stores this.
  steamInputApply =
    pkgs.writers.writePython3Bin "kernix-steam-input-apply" {flakeIgnore = ["E501"];}
    (builtins.readFile ./steam-input/apply.py);

  steamDesktop = pkgs.writeShellScriptBin "kernix-steam-desktop" ''
    # Coming from game mode, that session's Steam is still shutting down; a
    # second copy would just hand over its command line and exit.
    for _ in $(${pkgs.coreutils}/bin/seq 60); do
      ${pkgs.procps}/bin/pgrep -x steam >/dev/null || break
      ${pkgs.coreutils}/bin/sleep 0.5
    done
    # Before Steam starts: it rewrites its controller files while running.
    ${steamInputApply}/bin/kernix-steam-input-apply ${./steam-input/desktop.vdf} || true
    export LD_PRELOAD="${pkgs.extest}/lib/libextest.so:${pkgs.pkgsi686Linux.extest}/lib/libextest.so''${LD_PRELOAD:+:$LD_PRELOAD}"
    exec steam "$@"
  '';
in {
  home.packages = [wvkbd osk oskToggle steamMode steamDesktop];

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
