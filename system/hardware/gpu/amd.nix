# AMD discrete / APU graphics -- amdgpu kernel driver.
# radeonsi VA-API, RADV Vulkan (Mesa default; AMDVLK was dropped from nixpkgs).
{
  config,
  lib,
  ...
}:
lib.mkIf (config.kernix.hardware.enable && config.kernix.gpu == "amd") {
  services.xserver.videoDrivers = ["amdgpu"];

  boot.initrd.kernelModules = ["amdgpu"];

  hardware.graphics.enable = true;

  environment.sessionVariables = {
    LIBVA_DRIVER_NAME = "radeonsi";
  };
}
