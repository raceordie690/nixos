# Edit this configuration file to define what should be installed on
# your system. Help is available in the configuration.nix(5) man page, on
# https://search.nixos.org/options and in the NixOS manual (`nixos-help`).
{ config, lib, pkgs, unstablePkgs, ... }:

{

  imports = [
    # amdgpu.nix is already included via flake.nix
    ../../modules/rocm.nix
  ];

  # Optimizations for Zen 5 (Ryzen AI Max+ 395) and AI/LLM usage
  # (splash and amd_pstate=active are already provided by plymouth and nixos-hardware)
  boot.kernelParams = [
    "amd_iommu=off"
    "ttm.pages_limit=33554432"
    "amd_pstate_prefcore=1"
    "transparent_hugepage=always"
  ];

  # Remote access: SSH/RStudio over the Tailscale mesh.
  # One-time auth after rebuild: sudo tailscale up
  services.tailscale = {
    enable = true;
    openFirewall = true;
  };

  # Restrict Avahi to physical interfaces to avoid podman/veth mDNS conflicts
  services.avahi.settings.server.allow-interfaces = [ "enp191s0" "wlp192s0" ];

  # Periodic scrub for the 2-disk Btrfs RAID1 filesystem
  services.btrfs.autoScrub = {
    enable = true;
    interval = "monthly";
    fileSystems = [ "/" ];
  };

  # Re-arm Wake-on-LAN on every boot so a shutdown machine can be woken by
  # `wakeup on nixbeast` from nixserve. Mirrors nixserve's udev rule.
  services.udev.extraRules = lib.mkMerge [
    (lib.mkBefore ''ACTION=="add", SUBSYSTEM=="net", ATTR{type}=="1", RUN+="${pkgs.ethtool}/bin/ethtool -s %k wol g"'')
  ];

  # Prevent "ucsi_acpi USBC000:00: unknown error 256" log spam
  boot.blacklistedKernelModules = [ "ucsi_acpi" ];

  # Audio / KVM routing (WirePlumber 0.5+):
  # Prefer the C-Media USB HIFI AUDIO DAC/headset on the KVM hub over DP/HDMI
  # (40C1U) and dock (Plugable UD-4VPD) audio whenever it reconnects, while
  # keeping other sinks available at lower priority. Disable per-stream target
  # pinning so apps (e.g. Chrome) always follow the default sink back after a
  # KVM switch instead of staying stuck on a fallback sink.
  services.pipewire.wireplumber.extraConfig."50-kvm-audio" = {
    "wireplumber.settings" = {
      "node.stream.restore-target" = false;
    };
    "monitor.alsa.rules" = [
      {
        matches = [
          { "node.name" = "~alsa_output\\.usb-C-Media_Electronics_Inc\\._USB_HIFI_AUDIO-.*"; }
        ];
        actions.update-props = {
          "priority.session" = 2500;
        };
      }
      {
        matches = [
          { "node.name" = "~alsa_input\\.usb-C-Media_Electronics_Inc\\._USB_HIFI_AUDIO-.*"; }
        ];
        actions.update-props = {
          "priority.session" = 2600;
        };
      }
    ];
  };

  # Enable the base AMD GPU drivers (from amdgpu.nix).
  drivers.amdgpu.enable = true;
  # Enable the ROCm compute stack specifically for this host (from rocm.nix).
  drivers.rocm.enable = true;


  nix = {
    settings = {
      max-jobs = "auto";
      cores = 0;
      system-features = [ "gccarch-znver5" ];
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
  boot.kernelPackages = pkgs.linuxPackages_zen;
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
