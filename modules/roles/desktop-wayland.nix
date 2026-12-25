{ config, lib, pkgs, unstablePkgs, ... }:
let
  # This derivation packages all custom assets into a Nix store path.
  # All folders from `../assets` are copied into `$out/share/`
  # within the resulting package (e.g., wallpapers -> $out/share/wallpapers).
  custom-assets = pkgs.stdenv.mkDerivation {
    name = "robert-assets";
    src = ../assets;
    installPhase = ''
      mkdir -p $out/share
      cp -r $src/* $out/share/
    '';
  };

in
{
  # ============================================================================
  # Boot
  # ============================================================================
  boot.plymouth.enable = true;

  # ============================================================================
  # Desktop Hardware / Devices / User Groups (moved out of common.nix)
  # ============================================================================
  hardware.uinput.enable = true;
  hardware.i2c.enable = true; # Enable ddcutil to control monitor settings
  boot.kernelModules = [ "i2c-dev" ];

  services.udev.extraRules = ''
    KERNEL=="hidraw*", ATTRS{idVendor}=="fffe", ATTRS{idProduct}=="0009", TAG+="uaccess"
    KERNEL=="uinput", MODE="0660", GROUP="uinput"
    KERNEL=="i2c-[0-9]*", GROUP="i2c", MODE="0660"
  '';

  users.users.robert.extraGroups = [ "input" "uinput" "i2c" "scanner" "lp" ];

  programs.virt-manager.enable = true;

  # ============================================================================
  # Fonts
  # ============================================================================
  fonts = {
    fontconfig.enable = true;
    fontDir.enable = true;
    packages = with pkgs; [
      monoid
      victor-mono
      cascadia-code
      font-awesome
      google-fonts
      dejavu_fonts
      open-sans
      nerd-fonts.jetbrains-mono
      nerd-fonts.symbols-only
      noto-fonts
      noto-fonts-color-emoji
    ];
  };

  # ============================================================================
  # Input
  # ============================================================================
  services.libinput = {
    enable = true;
    mouse.accelProfile = "adaptive";
    mouse.accelSpeed = "-0.425";
  };

  # ============================================================================
  # Sound / PipeWire
  # ============================================================================
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    # Use `pw-jack <app>` if JACK compatibility is needed (avoids global LD_LIBRARY_PATH)
  };

  # WirePlumber tuning
  services.pipewire.wireplumber.extraConfig.bluetoothEnhancements = {
    "monitor.bluez.properties" = {
      "bluez5.enable-sbc-xq" = true;
      "bluez5.enable-msbc" = true;
      "bluez5.enable-hw-volume" = true;
      "bluez5.roles" = [ "hsp_hs" "hsp_ag" "hfp_hf" "hfp_ag" ];
    };
  };

  # ============================================================================
  # Bluetooth
  # ============================================================================
  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
  };
  services.blueman.enable = true;

  # ============================================================================
  # Printing & Scanning (Epson)
  # ============================================================================
  services.printing = {
    enable = true;
    drivers = [ pkgs.epson-escpr ];
    browsing = true;
    defaultShared = false;
  };

  hardware.sane = {
    enable = true;
    extraBackends = [ pkgs.epkowa ];
  };

  environment.etc."sane.d/net.conf".text = ''
    172.19.168.30
  '';

  environment.etc."sane.d/epkowa.conf".text = ''
    # Enable network scanning for Epson scanners
    net autodiscovery
    net 172.19.168.30:9100
  '';

  environment.etc."sane.d/epsonscan.conf".text = ''
    192.168.1.0/24
    172.19.168.0/24
  '';

  # ============================================================================
  # Keyring (GNOME keyring unlocked at login for desktop sessions)
  # ============================================================================
  services.gnome.gnome-keyring.enable = true;
  security.pam.services.login.enableGnomeKeyring = true;

  # ============================================================================
  # Login / Display manager (Noctalia Greeter on greetd — matches lock screen)
  # ============================================================================
  # Leave `settings` unset so `/var/lib/noctalia-greeter/greeter.toml` stays
  # writable for `noctalia msg greeter-sync` (wallpaper, colors, monitors).
  services.displayManager.noctalia-greeter = {
    enable = true;
    passwordlessSyncUsers = [ "robert" ];
  };

  # rocm.nix locks /dev/dri/renderD* to root:render (0660, no uaccess ACL),
  # so the greetd greeter user needs video/render access for wlroots EGL/Vulkan.
  users.users.greeter.extraGroups = [ "video" "render" ];

  security.pam.services.greetd.enableGnomeKeyring = true;

  # Make sure X11 isn't also enabled in this role
  services.xserver.enable = lib.mkForce false;

  services.tumbler.enable = true;
  services.gvfs.enable = true;
  services.upower.enable = true;

  # ============================================================================
  # Hyprland / Wayland
  # ============================================================================
  programs.xwayland.enable = true;

  programs.hyprland = {
    enable = true;
    xwayland.enable = true;
  };

  xdg.portal = {
    enable = true;
    extraPortals = [
      pkgs.xdg-desktop-portal-gtk
    ];
  };

  # Wayland-friendly environment variables
  environment.variables = {
    QT_AUTO_SCREEN_SCALE_FACTOR = "1.3333";
    QT_SCREEN_SCALE_FACTORS = "1.3333";
    QT_QPA_PLATFORM = "wayland;xcb";
    XDG_SESSION_TYPE = "wayland";
    MOZ_ENABLE_WAYLAND = "1";
    NIXOS_OZONE_WL = "1";
  };

  # GTK file chooser defaults
  environment.etc."xdg/gtk-2.0/gtkfilechooser.ini".text = ''
    [Filechooser Settings]
    LocationMode=path-bar
    ShowHidden=false
    ShowSizeColumn=true
    GeometryX=0
    GeometryY=79
    GeometryWidth=948
    GeometryHeight=643
    SortColumn=name
    SortOrder=ascending
    StartupMode=recent
  '';

  # ============================================================================
  # Desktop packages
  # ============================================================================
  environment.systemPackages = with pkgs; [
    # Theming / GTK
    adwaita-icon-theme
    qt6Packages.qt6ct
    gtklock
    xsettingsd

    # Media
    vlc
    mpv

    # Terminal / shell extras
    kitty
    figlet
    ranger

    # GUI utilities
    networkmanagerapplet
    pavucontrol
    gparted
    fontpreview
    wl-color-picker
    ddcutil
    via           # QMK keyboard config

    # Wayland utilities
    unstablePkgs.wlr-randr
    wireplumber   # CLI tool (service is managed by pipewire module)

    # Scanner
    epsonscan2

    # Custom assets (wallpapers, etc.)
    custom-assets
  ];
}
