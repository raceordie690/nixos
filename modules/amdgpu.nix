{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.drivers.amdgpu;
in
{
  options.drivers.amdgpu = {
    enable = lib.mkEnableOption "Enable comprehensive AMD GPU driver configuration";
  };

  config = lib.mkIf cfg.enable {
    # This ensures the amdgpu kernel module is loaded early in the boot process,
    # which is crucial for features like Plymouth boot screens and stable display output.
    boot.initrd.kernelModules = [ "amdgpu" ];
    # Blacklist the older 'radeon' driver to prevent conflicts with 'amdgpu'.
    boot.blacklistedKernelModules = [ "radeon" ]; # This is now handled by nixos-hardware

    # Core graphics packages and 32-bit support for gaming (e.g., Steam via Proton).
    hardware.graphics = {
      enable = true;
      enable32Bit = true;
      extraPackages = with pkgs; [
        libva # Video Acceleration API
      ];
    };

    # These settings are for an X11 session. They won't have an effect
    # with your current Wayland setup but are good to have for a complete module
    # in case you switch to an X11 session later.
    services.xserver = lib.mkIf config.services.xserver.enable {
      # The generic `enableTearFree` option was removed. This is the modern
      # equivalent for the `amdgpu` driver to prevent screen tearing in X11.
      # It requires `videoDrivers` to be set to `[ "amdgpu" ]`.
      videoDrivers = [ "amdgpu" ];
    };

    environment.systemPackages = with pkgs; [
      clinfo
      vulkan-tools
      libva-utils # For checking hardware acceleration status with `vainfo`
    ];

    # The following are commented out but can be useful:
    # `lact` is a useful GUI tool for controlling and monitoring your AMD GPU.
    # environment.systemPackages = [ pkgs.lact ];
    # services.lactd.enable = true;
  };
}