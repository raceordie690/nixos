# Edit this configuration file to define what should be installed on
# your system. Help is available in the configuration.nix(5) man page, on
# https://search.nixos.org/options and in the NixOS manual (`nixos-help`).
{ config, lib, pkgs, ... }:

{


  imports = [
    # common.nix and amdgpu.nix are already included via flake.nix
    ../../modules/roles/windows-vm.nix
  ];

  # Optimizations for Zen 2 (Threadripper 3000)
  boot.kernelParams = [
    "iommu=pt"
    "transparent_hugepage=always"
    "amd_pstate=passive"
    # 1GB hugepages for virtiofs + VFIO GPU passthrough
    # 64 pages = 64GB (matches Windows VM RAM allocation)
    "default_hugepagesz=1G"
    "hugepagesz=1G"
    "hugepages=64"
  ];

  # Restrict Avahi to the real network interface only — Podman (podman*/veth*)
  # and the VM bridge cause hostname conflict probes that rename the host to nixserve-4.local.
  services.avahi.settings.server.allow-interfaces = [ "br0" ];

  # ============================================================================
  # Network Bridge for VM (br0 bridges the LAN interface to the VM)
  # ============================================================================
  # Disable NetworkManager - it conflicts with manual bridge configuration
  networking.networkmanager.enable = lib.mkForce false;
  
  # Use systemd-networkd to manage the bridge
  networking.useNetworkd = true;
  
  # Configure the bridge and physical interface
  networking.bridges.br0.interfaces = [ "enp69s0" ];
  networking.interfaces.br0.useDHCP = true;
  networking.interfaces.enp69s0.useDHCP = false;
  
  # Enable systemd-networkd service
  systemd.network.enable = true;

  # Enable the base AMD GPU drivers (from amdgpu.nix).
  drivers.amdgpu.enable = true;

  nix = {
    settings = {
      max-jobs = "auto";
      cores = 0;
      system-features = [ "gccarch-znver2" ];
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
  
  # Use a specific kernel version for this host.
  # Use the latest kernel from unstable for maximum hardware support.
  # Choose which ZFS you want (stable or bleeding-edge)
  #boot.zfs.package = pkgs.zfsUnstable;   # or: pkgs.zfsUnstable

  # Use the NixOS 26.11 default LTS kernel (ZFS-supported).
  boot.kernelPackages = pkgs.linuxPackages_6_18;
   # Use the systemd-boot EFI boot loader.
  boot.loader = {
    systemd-boot.enable = true;
    efi.canTouchEfiVariables = true;
    # This script runs during `nixos-rebuild switch` to back up the primary EFI partition.
    #systemd-boot.extraInstallCommands = ''
    #  set -euxo pipefail
    #  export PATH=${pkgs.coreutils}/bin:${pkgs.util-linux}/bin:${pkgs.rsync}/bin:$PATH

      # Define backup EFI partition
#      BACKUP_EFI_PART="/dev/disk/by-partuuid/dafe0025-dfd4-460c-a041-6ba57fd0858b"

      # Mount secondary EFI partition
#      mkdir -p /mnt/efibackup
#      mount "$BACKUP_EFI_PART" /mnt/efibackup

      # Mirror contents from primary EFI partition (/boot/efi) to the backup
#      rsync -a --delete /efi/ /mnt/efibackup/

#      umount /mnt/efibackup
#    '';
  };

  # Mount hugetlbfs for 1GB pages so libvirt can use hugepages for the Windows VM
  fileSystems."/dev/hugepages1G" = {
    device = "hugetlbfs";
    fsType = "hugetlbfs";
    options = [ "pagesize=1G" ];
  };

  # ============================================================================
  # Samba — share /flash and Windows disk over SMB3 for authenticated LAN/Tailscale access
  # ============================================================================
  networking.firewall.extraInputRules = ''
    # Allow SMB3 from local LAN only (Tailscale is trusted via tailscale0)
    ip saddr { 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16 } tcp dport 445 accept
    ip6 saddr { fc00::/7, fe80::/10 } tcp dport 445 accept
  '';

  services.samba = {
    enable = true;
    openFirewall = false; # Opened for LAN (extraInputRules) + tailscale0 (trustedInterfaces)
    settings = {
      global = {
        workgroup = "WORKGROUP";
        "server string" = "nixserve";
        security = "user";
        "server min protocol" = "SMB3";
        "smb encrypt" = "required";
        "disable netbios" = "yes";
        "smb ports" = "445";
        "hosts allow" = "192.168.0.0/16 10.0.0.0/8 172.16.0.0/12 100.64.0.0/10 127.0.0.1 ::1 fc00::/7 fe80::/10";
        "hosts deny" = "ALL";
      };
      flash = {
        path = "/flash";
        browseable = "yes";
        writable = "yes";
        "guest ok" = "no";
        "valid users" = "robert";
        comment = "Flash ZFS dataset";
      };
      windisk = {
        path = "/mnt/windisk";
        browseable = "yes";
        writable = "no";
        "guest ok" = "no";
        "valid users" = "robert";
        comment = "Windows VM disk (read-only)";
      };
    };
  };

  # List packages installed in system profile.
  # You can use https://search.nixos.org/ to find more packages (and options).
  # GPU-related tools are now managed by the amdgpu.nix module.
  environment.systemPackages = with pkgs;
    [
      lm_sensors # For monitoring CPU temperatures
    ]; # Add other nixserve-specific packages here

  # Merge udev rules from multiple modules.
  # A rule to enable Wake-on-LAN for ethernet devices is included here.
  services.udev.extraRules = lib.mkMerge [
    (lib.mkBefore ''ACTION=="add", SUBSYSTEM=="net", ATTR{type}=="1", RUN+="${pkgs.ethtool}/bin/ethtool -s %k wol g"'')
  ];

  # Remote-access relay on the tailnet: always-on box that can Wake-on-LAN
  # nixbeast/nixboss when shut down (wakeup command, homemanager/wakeup.nix).
  # One-time auth after rebuild: sudo tailscale up
  services.tailscale = {
    enable = true;
    openFirewall = true;
  };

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
  system.stateVersion = "25.11"; # Did you read the comment?
}
