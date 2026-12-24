# Desktop options -- kernix.desktop.{enable, monitors, lock, idle}
# Hyprland-specific options are in ./hyprland/options.nix.
{lib, ...}: let
  monitorType = import ../../lib/monitor-type.nix {inherit lib;};
in {
  options.kernix.desktop = {
    enable = lib.mkEnableOption "desktop environment (Hyprland)";

    monitors = lib.mkOption {
      type = lib.types.listOf monitorType.submodule;
      default = monitorType.default;
      description = "Monitor configurations for this host.";
    };

    # Locking is only safe where the lock can be left again: it needs a
    # keyboard and an account password. A host without either turns this
    # off instead of shipping a lock screen it cannot dismiss.
    lock.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Screen lock (hyprlock): the idle lock, lock before sleep, Super+Escape and the power menu's Lock entry.";
    };

    idle.dimBrightness = lib.mkOption {
      type = lib.types.str;
      default = "10";
      description = "Backlight level the screen dims to after five idle minutes, as passed to `brightnessctl set`: a raw value, or a percentage such as \"10%\". Raw values depend on the panel's backlight range.";
    };
  };
}
