{
  description = "My NixOS configuration";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixos-hardware.url = "github:NixOS/nixos-hardware";
    nixos-hardware.inputs.nixpkgs.follows = "nixpkgs";
    sops-nix.url = "github:Mic92/sops-nix";
    sops-nix.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs = { self, nixpkgs, nixpkgs-unstable, nixos-hardware, sops-nix, ... }:
    let
      # Standard host builder helper
      mkHost = { hostname, system ? "x86_64-linux", modules ? [ ], extraOverlays ? [ ] }:
        nixpkgs.lib.nixosSystem {
          inherit system;
          specialArgs = {
            inherit hostname nixpkgs sops-nix;
            unstablePkgs = import nixpkgs-unstable { inherit system; config.allowUnfree = true; };
          };
          modules = [
            {
              nixpkgs.overlays = extraOverlays;
              nixpkgs.config.allowUnfree = true;
            }
          ] ++ modules;
        };

      # Helper for installer ISOs
      mkInstallerHost = { hostname, system ? "x86_64-linux", modules ? [ ] }:
        nixpkgs.lib.nixosSystem {
          inherit system;
          specialArgs = { inherit hostname nixpkgs; };
          modules = modules;
        };

    in {
      nixosConfigurations = {
        nixboss = mkHost {
          hostname = "nixboss";
          modules = [
            sops-nix.nixosModules.sops
            ./modules/sops-config.nix
            nixos-hardware.nixosModules.common-cpu-amd
            nixos-hardware.nixosModules.common-cpu-amd-pstate
            nixos-hardware.nixosModules.common-gpu-amd
            "${nixos-hardware}/common/cpu/amd/raphael/igpu.nix"
            ./modules/amdgpu.nix
            ./modules/common.nix
            ./modules/zfs-common.nix
            ./modules/roles/desktop-wayland.nix
            ./hosts/nixboss/hardware-configuration.nix
            ./hosts/nixboss/configuration.nix
          ];
        };

        nixbeast = mkHost {
          hostname = "nixbeast";
          # Strix Halo MES firmware (gc_11_5_1_mes_2.bin) previously used a pinned
          # copy from kernel.org commit c092c748; firmware reverted upstream 2025-12-01
          # and has since been re-fixed (2026-08/09/10). Pin removed 2026-11.
          modules = [
            sops-nix.nixosModules.sops
            ./modules/sops-config.nix
            nixos-hardware.nixosModules.common-cpu-amd
            nixos-hardware.nixosModules.common-cpu-amd-pstate
            nixos-hardware.nixosModules.common-gpu-amd
            ./modules/amdgpu.nix
            ./modules/common.nix
            ./modules/roles/desktop-wayland.nix
            ./modules/roles/rstudio-server.nix # Also enable RStudio on nixbeast
            ./hosts/nixbeast/hardware-configuration.nix
            ./hosts/nixbeast/configuration.nix
          ];
        };

        nixserve = mkHost {
          hostname = "nixserve";
          modules = [
            sops-nix.nixosModules.sops
            ./modules/sops-config.nix
            nixos-hardware.nixosModules.common-cpu-amd
            nixos-hardware.nixosModules.common-cpu-amd-pstate
            nixos-hardware.nixosModules.common-gpu-amd
            ./modules/amdgpu.nix
            ./modules/common.nix
            ./modules/zfs-common.nix
            ./modules/roles/rstudio-server.nix # Add the new RStudio system service
            ./hosts/nixserve/hardware-configuration.nix
            ./hosts/nixserve/configuration.nix
          ];
        };

        installer = mkInstallerHost {
          hostname = "installer";
          modules = [ ./modules/installer.nix ];
        };
      };

      devShells.x86_64-linux.default =
        let
          pkgs = nixpkgs.legacyPackages.x86_64-linux;
        in
        pkgs.mkShell {
          name = "nixos-config-shell";
          nativeBuildInputs = [
            pkgs.nixos-rebuild
            pkgs.sops
            pkgs.nixfmt
            pkgs.statix
            pkgs.deadnix
          ];
          shellHook = ''
            echo "Welcome to the NixOS configuration shell."
            rebuild() {
              nixos-rebuild "$2" --flake ".#$1" --sudo
            }
          '';
        };
    };
}
