# Gaming -- sub-modules declare their own options.
{
  config,
  lib,
  pkgs,
  ...
}: let
  deck = config.kernix.gaming.deck.enable;
in {
  imports = [
    ./options.nix
    ./steam
    ./couch
    ./sunshine
  ];

  config = lib.mkIf config.kernix.gaming.enable {
    # Gaming implies desktop
    kernix.desktop.enable = lib.mkDefault true;

    # 32-bit graphics libraries and gamescope WSI layer for Steam/Proton.
    # On the Deck, Jovian installs the WSI layer matching its own gamescope.
    hardware.graphics = {
      enable32Bit = true;
      extraPackages = lib.optional (!deck) pkgs.gamescope-wsi;
      extraPackages32 = lib.optional (!deck) pkgs.pkgsi686Linux.gamescope-wsi;
    };

    # Kill runaway processes before the system fully OOMs and freezes.
    # On the Deck, Jovian enables earlyoom with Valve's absolute thresholds.
    services.earlyoom = lib.mkIf (!deck) {
      enable = true;
      # Kill at 4% free RAM / 4% free swap (sensible for 32-64 GB desktop).
      freeMemThreshold = 4;
      freeSwapThreshold = 4;
    };
  };
}
