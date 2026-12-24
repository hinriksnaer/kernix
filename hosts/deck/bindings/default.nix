# Steam Deck button bindings for the Hyprland desktop (Home Manager module,
# imported from ../home.nix).
#
#   L4  held    Super
#   L5  held    Shift
#   R5  press   toggle the on-screen keyboard (kernix-osk-toggle)
#
# In desktop mode the back buttons produce no input events of their own, so
# ./back-buttons.py reads the controller's raw HID reports and turns them
# into key presses and commands; the mapping table lives at the top of that
# script. ../hyprland.lua starts it with the session.
{pkgs, ...}: let
  backButtons =
    pkgs.writers.writePython3Bin "kernix-deck-back-buttons" {flakeIgnore = ["E501"];}
    (builtins.readFile ./back-buttons.py);
in {
  home.packages = [backButtons];
}
