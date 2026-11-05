# Edit this configuration file to define what should be installed on
# your system. Help is available in the configuration.nix(5) man page, on
# https://search.nixos.org/options and in the NixOS manual (`nixos-help`).
{ config, lib, pkgs, unstablePkgs, ... }:

{

  imports = [
    # amdgpu.nix is already included via flake.nix
    ../../modules/rocm.nix
    ../../modules/roles/windows-vm.nix
  ];

  # Optimizations for Zen 5 (Ryzen AI Max+ 395) and AI/LLM usage
  boot.kernelParams = [
    "splash"
    "amd_iommu=off"
    "ttm.pages_limit=33554432"
    "amd_pstate=active"
    "amd_pstate_prefcore=1"
    "transparent_hugepage=always"
  ];

  # ============================================================================
  # Network Bridge for VM (br0 bridges enp191s0 to LAN)
  # ============================================================================
  networking.bridges.br0.interfaces = [ "enp191s0" ];
  networking.interfaces.br0.useDHCP = true;
  networking.interfaces.enp191s0.useDHCP = false;

  # Remote access: SSH over the Tailscale mesh only (nothing exposed to the
  # internet). One-time auth after rebuild: sudo tailscale up
  services.tailscale.enable = true;

  # Re-arm Wake-on-LAN on every boot so a shutdown machine can be woken by
  # `wakeup on nixbeast` from nixserve. Mirrors nixserve's udev rule.
  services.udev.extraRules = lib.mkMerge [
    (lib.mkBefore ''ACTION=="add", SUBSYSTEM=="net", ATTR{type}=="1", RUN+="${pkgs.ethtool}/bin/ethtool -s %k wol g"'')
  ];

  # Prevent "ucsi_acpi USBC000:00: unknown error 256" log spam
  boot.blacklistedKernelModules = [ "ucsi_acpi" ];

  # Enable the base AMD GPU drivers (from amdgpu.nix).
  drivers.amdgpu.enable = true;
  # Enable the ROCm compute stack specifically for this host (from rocm.nix).
  drivers.rocm.enable = true;


  nix = {
    settings = {
      max-jobs = "auto";
      cores = 0;
      system-features = [ "gccarch-znver5" "benchmark" "big-parallel" "kvm" "nixos-test" ];
    };

  };

  # Podman is enabled globally in modules/common.nix (replaces docker).

  # Pin UIDs/GIDs so container mounts (rocker/rstudio) can map them statically.
  users.users.robert = {
    uid = 1000;
  };

  users.users.craig = {
    isNormalUser = true;
    uid = 1001;
    home = "/home/craig";
    createHome = true;
    shell = pkgs.bash;
  };

  # Use the standard Zen kernel for this host.
  boot.kernelPackages = pkgs.linuxPackagesFor pkgs.linux_zen;
  #boot.kernelPackages = pkgs.linuxPackages_zen;
   # Use the systemd-boot EFI boot loader.
  boot.loader = {
    systemd-boot.enable = true;
    efi.canTouchEfiVariables = true;
  };

  # List packages installed in system profile.
  # You can use https://search.nixos.org/ to find more packages (and options).
  # GPU-related tools are now managed by the amdgpu.nix module.
  environment.systemPackages = [ ]; # Add other nixbeast-specific packages here

  # This option defines the first version of NixOS you have installed on this particular machine,
  # and is used to maintain compatibility with application data (e.g. databases) created on older NixOS versions.
  #
  # Most users should NEVER change this valueafter the initial install, for any reason,
  # even if you've upgraded your system to a new NixOS release.
  #
  # This value does NOT affect the Nixpkgs version your packages and OS are pulled from,
  # so changing it will NOT upgrade your system - see https://nixos.org/manual/nixos/stable/#sec-upgrading for how
  # to actually do that.
  #
  # This value being lower than the current NixOS release does NOT mean your system is
  # out of date, out of support, or vulnerable.
  #
  # Do NOT change this value unless you have manually inspected all the changes it would make to your configuration,
  # and migrated your data accordingly.
  #
  # For more information, see `man configuration.nix` or https://nixos.org/manual/nixos/stable/options#opt-system.stateVersion .
  system.stateVersion = "25.05"; # Did you read the comment?
}
