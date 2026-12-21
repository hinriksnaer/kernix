# Mako notification daemon.
# Theme colors loaded at runtime via include (swapped by kernix-theme-set).
{
  config,
  host,
  lib,
  ...
}:
lib.mkIf host.desktop.enable {
  kernix.theme.hooks = ["mako"];

  # D-Bus activation goes through `SystemdService=mako.service`. On non-NixOS
  # hosts the profile's share/systemd/user is not on the user unit path, so
  # link the packaged unit into ~/.local/share/systemd/user.
  systemd.user.packages = [config.services.mako.package];

  services.mako = {
    enable = true;

    settings = {
      width = 420;
      height = 110;
      padding = 10;
      border-size = 2;
      border-radius = 8;
      font = "${host.font.monospace} SemiBold 11";

      anchor = "top-right";
      outer-margin = 20;

      default-timeout = 5000;
      ignore-timeout = 0;
      max-visible = 5;
      sort = "-time";

      max-icon-size = 48;
      group-by = "app-name";

      # Theme colors (symlinked by kernix-theme-apply)
      include = "~/.config/mako/theme.conf";
    };
  };
}
