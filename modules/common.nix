{ config, lib, pkgs, ... }:
let
  user = "robert";
in
{

  boot = {
    # silence first boot output
    consoleLogLevel = 3;

    kernelParams = [
        "quiet"
        "boot.shell_on_fail"
        "udev.log_priority=3"
        "rd.systemd.show_status=auto"
    ];

    # Use tmpfs for /tmp for performance and reduced disk wear
    tmp.useTmpfs = true;
    tmp.tmpfsSize = "25%";
  };


  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
  # Use the recommended setting for firmware. This includes most common firmware
  # (including Realtek rtw88) without pulling in everything, which can cause
  # breakages when packages are removed from nixpkgs.
  hardware.enableRedistributableFirmware = true;
  hardware.cpu.amd.updateMicrocode = true;
  # Podman is the container runtime (replaces docker). dockerCompat installs a
  # `docker` -> `podman` alias for muscle-memory compatibility.
  virtualisation.podman = {
    enable = true;
    dockerCompat = true;
    autoPrune = {
      enable = true;
      dates = "weekly";
    };
  };
  boot.loader.systemd-boot.configurationLimit = 10;

  nix.channel.enable = false;

  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 30d";
  };

  # Add settings for the Nix daemon here.
  nix.settings = {
    # Ensure flakes are enabled.
    experimental-features = [ "nix-command" "flakes" ];
    # Add 'robert' to trusted-users to allow user-level flake evaluation and builds.
    #trusted-users = [ "root" user ];
    allowed-users = [ "@wheel" ];
    sandbox = true;
    # Increase the download buffer to 96 MiB to handle larger files.
    # The value is in bytes. 96 * 1024 * 1024 = 100,663,296
    download-buffer-size = 100663296;
    auto-optimise-store = true;
  };

  # Increase file descriptor limits for large builds
  systemd.settings.Manager = {
    DefaultLimitNOFILE = "1048576";
  };

  security.pam.loginLimits = [
    { domain = "*"; type = "-"; item = "nofile"; value = "1048576"; }
  ];

  # Baseline kernel & network stack hardening (checkReversePath is managed by
  # networking.firewall, which defaults to "loose" in 26.11 for Tailscale)
  boot.kernel.sysctl = {
    "kernel.kptr_restrict" = 2;
    "kernel.dmesg_restrict" = 1;
    "kernel.unprivileged_bpf_disabled" = 1;
    "kernel.yama.ptrace_scope" = 1;
    "fs.protected_hardlinks" = 1;
    "fs.protected_symlinks" = 1;
    "fs.suid_dumpable" = 0;

    "net.ipv4.tcp_syncookies" = 1;
    "net.ipv4.conf.all.accept_redirects" = 0;
    "net.ipv4.conf.default.accept_redirects" = 0;
    "net.ipv4.conf.all.secure_redirects" = 0;
    "net.ipv4.conf.default.secure_redirects" = 0;
    "net.ipv6.conf.all.accept_redirects" = 0;
    "net.ipv6.conf.default.accept_redirects" = 0;
    "net.ipv4.conf.all.send_redirects" = 0;
    "net.ipv4.conf.default.send_redirects" = 0;
    "net.ipv4.conf.all.accept_source_route" = 0;
    "net.ipv4.conf.default.accept_source_route" = 0;
    "net.ipv6.conf.all.accept_source_route" = 0;
    "net.ipv6.conf.default.accept_source_route" = 0;
    "net.ipv4.icmp_echo_ignore_broadcasts" = 1;
    "net.ipv4.icmp_ignore_bogus_error_responses" = 1;
    "net.ipv4.tcp_rfc1337" = 1;
  };

  # Locale/time
  time.timeZone = "America/Chicago";
  services.timesyncd.enable = true;
  i18n.defaultLocale = "en_US.UTF-8";

  services.resolved = {
    enable = true;
    settings.Resolve = {
      FallbackDNS = [ "9.9.9.9#dns.quad9.net" "1.1.1.1#cloudflare-dns.com" ];
      DNSOverTLS = "opportunistic";
      LLMNR = "false";
      MulticastDNS = "false"; # Avahi owns mDNS; avoids port 5353 conflict
    };
  };

  # Networking with WiFi support
  networking = {
    useDHCP = lib.mkDefault true;
    nftables.enable = true;
    networkmanager = {
      enable = true;
      dns = "systemd-resolved";
      wifi = {
        powersave = false;  # Disable WiFi power saving for better performance
        backend = "wpa_supplicant";
      };
      plugins = [ ];
    };

    search = [ ];

    firewall = {
      enable = true;
      trustedInterfaces = [ "tailscale0" ];
      extraInputRules = ''
        # Allow SSH from local LAN only (Tailscale is trusted via tailscale0; blocks public IPv6)
        ip saddr { 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16 } tcp dport 22 accept
        ip6 saddr { fc00::/7, fe80::/10 } tcp dport 22 accept
      '';
    };
  };

  # Enable wireless regulatory domain for WiFi
  hardware.wirelessRegulatoryDatabase = true;

  services.avahi = {
    enable = true;
    openFirewall = true;
    nssmdns4 = true;
    settings = {
      server = {
        use-ipv4 = true;
        use-ipv6 = true;
      };
      publish = {
        disable-publishing = false;
        publish-addresses = true;
        publish-workstation = true;
      };
    };
  };

  # Firmware
  services.fwupd.enable = true;

  # SSH and locate
  services.openssh = {
    enable = true;
    openFirewall = false; # Opened for LAN (extraInputRules) + tailscale0 (trustedInterfaces)
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
      AllowUsers = [ user ];
      X11Forwarding = false;
      MaxAuthTries = 3;
    };
  };
  services.locate = {
    enable = true;
    package = pkgs.plocate;
  };

  # User
  users.users.${user} = {
    isNormalUser = true;
    extraGroups = [ "wheel" "kvm" "libvirtd" "networkmanager" "audio" "video" "render" "netdev" ];
    openssh.authorizedKeys.keys = [
      "ecdsa-sha2-nistp521 AAAAE2VjZHNhLXNoYTItbmlzdHA1MjEAAAAIbmlzdHA1MjEAAACFBAGOvoX3deODoSn/brDTWYmLAgLVpCJC5fuKvWXNj+oVFYt3fA9S3B8ZAs8H867tJhAbRz3FunMYJ+vPG1WqcTk0lgBY2whugExPd6WxhrTb3NVVW2Z+t6W3B5pE0nw6BL0zk+9vimIp3y0d8PBADU/5jeYz+7HodzdEol75EnX1btXeGg== robert@nixboss"
    ];
  };

  users.groups.netdev = {};
  security.sudo.wheelNeedsPassword = false;

  # OVMF files for libvirt
  environment.etc."ovmf/edk2-x86_64-secure-code.fd".source =
    config.virtualisation.libvirtd.qemu.package + "/share/qemu/edk2-x86_64-secure-code.fd";
  environment.etc."ovmf/edk2-i386-vars.fd".source =
    config.virtualisation.libvirtd.qemu.package + "/share/qemu/edk2-i386-vars.fd";

  # Core packages shared by all hosts
  environment.systemPackages = with pkgs; [
    home-manager
    toolbox # Tool for containerized command line environments on Linux
    neovim
    vim
    fastfetch # replaced neofetch (removed in 26.05, unmaintained upstream)
    btop
    stow
    swtpm
    htop
    git
    wget
    ripgrep
    unzip
    tldr
    trash-cli
    zoxide
    gnumake
    pkg-config
    mbuffer
    curl
    parallel
    imagemagick
    sops
    python3 # moved from python312; 3.13.15 in 26.05 (3.12 doc build is broken there)

    # Networking diagnostics (useful on all hosts including servers)
    iw                # Modern wireless configuration tool
    ethtool           # Ethernet configuration
    speedtest-cli     # Network speed testing
    iperf3            # Network performance testing
  ];


  # Virtualization stack (all hosts may run VMs)
  virtualisation.libvirtd = {
    enable = true;
    onShutdown = "suspend";
    onBoot = "ignore";
    qemu = {
      package = pkgs.qemu_kvm; # Use the KVM-enabled QEMU package.
      swtpm.enable = true;
      runAsRoot = false;
    };
  };
  virtualisation.spiceUSBRedirection.enable = true;
}
