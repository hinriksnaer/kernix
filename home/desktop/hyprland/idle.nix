# Hypridle -- idle daemon for screen dimming, locking, and suspend.
# The lock steps exist only on hosts with a lock screen
# (kernix.desktop.lock.enable); the dim level is kernix.desktop.idle.dimBrightness.
{
  pkgs,
  host,
  lib,
  ...
}: let
  lock = host.desktop.lock.enable;
in
  lib.mkIf host.desktop.enable {
    services.hypridle = {
      enable = true;

      settings = {
        general =
          {
            after_sleep_cmd = "hyprctl dispatch dpms on";
          }
          // lib.optionalAttrs lock {
            lock_cmd = "pidof hyprlock || hyprlock";
            before_sleep_cmd = "loginctl lock-session";
          };

        listener =
          [
            # Dim screen after 5 minutes
            {
              timeout = 300;
              on-timeout = "${pkgs.brightnessctl}/bin/brightnessctl -s set ${host.desktop.idle.dimBrightness}";
              on-resume = "${pkgs.brightnessctl}/bin/brightnessctl -r";
            }
          ]
          # Lock screen after 10 minutes
          ++ lib.optional lock {
            timeout = 600;
            on-timeout = "loginctl lock-session";
          }
          ++ [
            # Turn off display after 15 minutes
            {
              timeout = 900;
              on-timeout = "hyprctl dispatch dpms off";
              on-resume = "hyprctl dispatch dpms on";
            }
          ];
      };
    };
  }
