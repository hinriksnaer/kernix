{lib, ...}: {
  options.kernix.gaming.enable = lib.mkEnableOption "gaming (Steam, gamescope, etc.)";

  options.kernix.gaming.battlenet.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Battle.net and World of Warcraft via umu, with the add-on sync and TradeSkillMaster app (requires gaming.enable).";
  };
}
