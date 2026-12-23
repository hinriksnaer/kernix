# Monitor submodule type -- shared between lib/kernix-options.nix
# and home/desktop/monitors.nix to keep the types in sync.
{lib}:
with lib; {
  submodule = types.submodule {
    options = {
      name = mkOption {
        type = types.str;
        default = "";
        description = "Monitor output name (e.g. HDMI-A-1, eDP-1). Empty for auto-detect.";
      };
      resolution = mkOption {
        type = types.str;
        default = "preferred";
        description = "Resolution string (e.g. 7680x2160@120, preferred).";
      };
      position = mkOption {
        type = types.str;
        default = "auto";
        description = "Position (e.g. 0x0, auto, auto-right).";
      };
      scale = mkOption {
        type = types.float;
        default = 1.0;
        description = "Display scale factor.";
      };
      transform = mkOption {
        type = types.ints.between 0 7;
        default = 0;
        description = "Output transform (wl_output_transform: 0 normal, 1 = 90, 2 = 180, 3 = 270 degrees, 4-7 flipped). Also applied to touch input.";
      };
      primary = mkOption {
        type = types.bool;
        default = false;
        description = "Whether this is the primary monitor.";
      };
      enabled = mkOption {
        type = types.bool;
        default = true;
        description = "Whether this monitor is enabled.";
      };
      workspace = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "Default workspace for this monitor.";
      };
    };
  };

  default = [
    {
      name = "";
      resolution = "preferred";
      position = "auto";
      scale = 1.0;
      primary = true;
    }
  ];
}
