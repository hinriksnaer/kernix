{lib, ...}: {
  options.kernix.gaming.enable = lib.mkEnableOption "gaming (Steam, gamescope, etc.)";

  # Steam Deck: Jovian NixOS owns game mode (its own gamescope build and
  # session, Steam package, earlyoom tuning). Setting this turns off the
  # pieces of system/gaming that would collide with it. The host itself
  # imports the Jovian module and sets jovian.* (see hosts/deck).
  options.kernix.gaming.deck.enable = lib.mkEnableOption "Steam Deck mode (game mode provided by Jovian NixOS)";
}
