# Steam Deck host -- handheld. Boots straight into the Steam Deck UI
# (Jovian NixOS); "Switch to Desktop" lands in the normal kernix Hyprland
# session, and logging out of Hyprland returns to game mode.
#
# Jovian is imported here rather than in flake.nix's mkHost so its overlay
# and modules never touch the other hosts. The same goes the other way:
# where Jovian and the shared modules both set something, the override is
# in this file ("Jovian overlaps" below), so system/ and home/ carry no
# Deck special cases.
#
# Build on the desktop and push -- Jovian's Valve kernel has no binary
# cache, and compiling it on the Deck takes hours:
#   nixos-rebuild switch --flake .#deck --target-host <user>@kernix-deck --sudo
{
  inputs,
  lib,
  pkgs,
  ...
}: let
  username = "softmax";
in {
  imports = [
    inputs.jovian.nixosModules.default
    inputs.disko.nixosModules.disko
    ./disko.nix
    ./hardware-configuration.nix
  ];

  # The Deck is administered from the desktop (see the nixos-rebuild
  # --target-host line above), so it is the one host that runs sshd.
  # Key-only: the account has no password until one is set with `passwd`.
  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
    };
  };
  users.users.${username} = {
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJKH7w/PW+dg6EsbmlxgkEr3UY3Zzg6Lm2Nivd0zzgA3"
    ];
    # Start the user's systemd manager at boot and keep it across session
    # switches, so the Remote Control unit in ./home.nix is always up.
    linger = true;
  };

  # User-level Deck additions (on-screen keyboard, back-button mappings,
  # Steam-mode shortcut, display switching) are in ./home.nix.

  kernix = {
    inherit username;
    gpu = "amd";

    git = {
      name = "hinriksnaer";
      email = "hgudmund@redhat.com";
    };

    hardware = {
      wifi.powersave = true;
      # Nothing prints from a handheld.
      printing.enable = false;
    };

    desktop = {
      enable = true;
      # No keyboard and no account password: a lock screen could not be
      # dismissed on the device.
      lock.enable = false;
      # The panel's backlight runs 0-600000, so the default raw 10 is black.
      idle.dimBrightness = "10%";
      monitors = [
        {
          # Internal panel (LCD and OLED alike): natively 800x1280 portrait,
          # rotated 270 degrees to the 1280x800 landscape you actually see.
          name = "eDP-1";
          resolution = "preferred";
          position = "0x0";
          scale = 1.0;
          transform = 3;
          primary = true;
        }
      ];
    };

    gaming = {
      enable = true;
      # Jovian brings its own gamescope build, WSI layer and game-mode
      # session.
      gamescope.enable = false;
      # The desktop's TTY3 couch session and Sunshine host have no place
      # here: Jovian is game mode, and the Deck is the Moonlight *client*.
      couch.enable = false;
      sunshine.enable = false;
    };

    apps.enable = true;
  };

  # ── Jovian overlaps ──
  # Settings that Jovian and the shared modules both define, resolved here
  # so the shared modules stay unaware of the Deck.

  # Jovian's PipeWire fork (1.6.12) already handles libcamera 0.8, so the
  # compat patch our nixpkgs pin still carries no longer applies and breaks
  # the build. Drop it; remove this override once nixpkgs drops the patch.
  services.pipewire.package = lib.mkForce (pkgs.jovianPackages.pipewire.overrideAttrs (old: {
    patches =
      builtins.filter
      (p: !(lib.hasSuffix "libcamera-0.8-compat.patch" (toString p)))
      (old.patches or []);
  }));

  # JACK emulation puts the PipeWire package's libjack on LD_LIBRARY_PATH for
  # every program. With Jovian that is Valve's 1.6.12 fork, which programs
  # built against nixpkgs' own PipeWire (1.6.11) cannot load: waybar dies
  # with an undefined-symbol error. Nothing on the Deck needs JACK.
  services.pipewire.jack.enable = lib.mkForce false;

  # extest is an LD_PRELOAD baked into the Steam FHS env, so it would also
  # load inside Jovian's game-mode session, where it crashes gamescope (see
  # the LD_PRELOAD note in home/gaming/couch.nix).
  programs.steam.extest.enable = lib.mkForce false;

  # Jovian passes Valve's absolute earlyoom thresholds (-M/-S). Leave the
  # percentage ones at the NixOS default rather than the 4% system/gaming
  # picks for a 32-64 GB desktop.
  services.earlyoom = {
    freeMemThreshold = lib.mkForce 10;
    freeSwapThreshold = lib.mkForce 10;
  };

  # Jovian sets the same value, and this option refuses two definitions at
  # equal priority even when they agree.
  boot.kernel.sysctl."net.ipv4.tcp_mtu_probing" = lib.mkForce true;

  jovian = {
    devices.steamdeck = {
      enable = true;
      # BIOS/controller firmware stays manual (fwupd is enabled by Jovian);
      # flip this once the install has proven itself.
      autoUpdate = false;
    };

    steam = {
      enable = true;
      # Boot into game mode via an auto-login SDDM, as SteamOS does.
      autoStart = true;
      user = username;
      # Session registered by programs.hyprland.withUWSM
      # (system/desktop/hyprland/config.nix).
      desktopSession = "hyprland-uwsm";
    };
  };
}
