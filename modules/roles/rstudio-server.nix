{ config, pkgs, lib, ... }:

let
  # Define each user's RStudio instance here.
  # Each entry gets its own podman container, systemd service, home mount, and port.
  rstudioUsers = [
    { username = "robert"; port = 8788; passwordSecret = "rstudio_password"; }
    { username = "craig";  port = 8787; passwordSecret = "craig_rstudio_password"; }
  ];

  # Primary group GID shared by interactive users (NixOS reserves gid 100 for `users`).
  usersGid = "100";

  # Build one oci-containers entry per user.
  containerFor = { username, port, passwordSecret, ... }: {
    name = "rstudio-server-${username}";
    value = {
      # Pin tag to match existing user R libraries under ~/R/x86_64-pc-linux-gnu-library/
      image = "docker.io/rocker/rstudio:4.6.1";
      autoStart = true;

      # Map the container's rstudio user to the host user so files written
      # from RStudio land under /home/<username> with the right ownership.
      environment = {
        USERID = toString config.users.users.${username}.uid;
        GROUPID = usersGid;
      };

      # sops secret must hold `PASSWORD=<value>` (systemd EnvironmentFile format).
      environmentFiles = [ config.sops.secrets.${passwordSecret}.path ];

      volumes = [ "/home/${username}:/home/rstudio" ];
      ports = [ "${toString port}:8787" ];
    };
  };

in
{
  # Podman is enabled globally in modules/common.nix. Pin the backend so the
  # generated systemd services use `podman run`.
  virtualisation.oci-containers.backend = "podman";
  virtualisation.oci-containers.containers = lib.listToAttrs (map containerFor rstudioUsers);

  # Declare each user's password secret. Owned by root (oci-containers services
  # run rootful podman), readable by systemd at unit start time.
  sops.secrets = lib.listToAttrs (map ({ passwordSecret, ... }: {
    name = passwordSecret;
    value = {};
  }) rstudioUsers);

  # Block rootful Podman netavark DNAT from exposing RStudio ports on LAN or
  # public IPv6 interfaces; allow loopback and Tailscale mesh traffic only.
  networking.nftables.tables.rstudio-guard = {
    family = "inet";
    content = ''
      chain prerouting {
        type filter hook prerouting priority -150; policy accept;
        iifname != { "lo", "tailscale0" } tcp dport { ${lib.concatMapStringsSep ", " (u: toString u.port) rstudioUsers} } drop
      }
    '';
  };
}
