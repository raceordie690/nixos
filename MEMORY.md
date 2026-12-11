# Persistent memory — nixos

## 2026-07-28 [nix][podman][docker] Docker 28 EOL forced podman migration
nixos-25.11 marks `docker_28` insecure (unmaintained since Nov 2025) and blocks
rebuilds. Migrated to podman via `virtualisation.oci-containers.containers`
(NixOS has no `virtualisation.containers.containers`/Quadlet module upstream —
verified via search.nixos.org/options). `common.nix:33` already had podman
enabled; docker was redundantly enabled in 3 places. See `modules/roles/rstudio-server.nix`
for the oci-containers pattern with sops `environmentFiles` (`PASSWORD=value` format).

## 2026-07-29 [nix][podman][oci-containers] Don't pass --restart in extraOptions
NixOS `virtualisation.oci-containers.containers` adds `--rm` to its `podman run`
invocation. Adding `--restart=unless-stopped` (or any restart policy) via
`extraOptions` makes podman refuse to start with: "the --rm option conflicts
with --restart". systemd's own `Restart=` directive on the generated unit
already handles restarts — just omit the flag.

## 2026-10-07 [nix][upgrade] 25.11→26.05 release hop fixups
nixos-25.11 is EOL/frozen (June 30, 2026) — `nix flake update` "succeeds" but
nixpkgs never moves; that stale-looking rev is the branch head, not a broken
lock. On 26.05: systemd stage-1 initrd rejects `boot.initrd.preLVMCommands`
(nixbeast pinned `initrd.systemd.enable = false` in hardware-configuration.nix);
`neofetch` removed (→ fastfetch); `python312` doc output fails sphinx build and
blocks system-path (→ python3/3.13); forcing unstable `rocmPackages` onto stable
breaks llama-cpp HIP linking (unstable LLVM needs glibc 2.44) — overlay removed
from flake.nix, stable ROCm now used.

## 2026-12-10 [nix][upgrade][security] 26.05→26.11 release hop, hardening & cleanup
- Upgraded `nixpkgs` flake input to `nixos-26.11` ("Zokor"), removed unused `home-manager` input, added `follows = "nixpkgs"` on `nixos-hardware` and `sops-nix`.
- Migrated `nixbeast` to systemd stage-1 initrd (scripted initrd removed in 26.11); removed `initrd.systemd.enable = false`, `preLVMCommands`, and unused `zfs-common.nix`; added `nvme` to `initrd.availableKernelModules` and enabled monthly `services.btrfs.autoScrub`.
- Podman 6 migrates BoltDB→SQLite on reboot and drops iptables for nftables: enabled `networking.nftables.enable = true` and `networking.firewall.enable = true` (trusting `tailscale0`, LAN-only SSH, and `networking.nftables.tables.rstudio-guard` at prerouting priority -150 so rootful netavark DNAT cannot expose RStudio ports on LAN/public IPv6).
- Removed broken `VK_ICD_FILENAMES` (`amd_icd64.json` was removed with AMDVLK) so RADV auto-discovers cleanly.
- Migrated `services.resolved.fallbackDns` to `services.resolved.settings.Resolve` with LLMNR/mDNS disabled (Avahi owns mDNS) and opportunistic DoT.
- Locked down `nixserve` Samba to SMB3 + required encryption + authenticated user `robert` (`sudo smbpasswd -a robert` required on `nixserve` after rebuild).
- `tuigreet` must invoke a wrapper calling `${config.programs.hyprland.package}/bin/start-hyprland --path ${config.programs.hyprland.package}/bin/Hyprland` rather than bare `hyprland` — otherwise standalone Home Manager's `~/.nix-profile/bin/hyprland` shadows `/run/current-system/sw/bin/hyprland` and crashes on GBM/glibc mismatch after NixOS upgrades. Keep `programs.hyprland` on stable `nixpkgs` so its glibc/Mesa matches `/run/opengl-driver`.
