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
