{
  description = "Greep NixOS Configuration";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.11";
    nixpkgs-unstable.url = "https://channels.nixos.org/nixos-unstable/nixexprs.tar.zst";

    nix-cachyos-kernel.url = "github:xddxdd/nix-cachyos-kernel/release";

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixos-hardware = {
      url = "github:NixOS/nixos-hardware/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Support Steam Deck (zooble). Jovian n'est validé que sur nixpkgs-unstable.
    jovian = {
      url = "github:Jovian-Experiments/Jovian-NixOS/development";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    home-manager-unstable = {
      url = "github:nix-community/home-manager/master";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    nur = {
      url = "github:nix-community/NUR";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixos-wsl = {
      url = "github:nix-community/nixos-wsl";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    plasma-manager = {
      url = "github:nix-community/plasma-manager";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };

    nix-flatpak.url = "github:gmodena/nix-flatpak/?ref=latest";

    spicetify-nix = {
      url = "github:Gerg-L/spicetify-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    sc0710 = {
      url = "github:Nakildias/sc0710";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    hermes-agent = {
      url = "github:NousResearch/hermes-agent";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Blocklists
    ads = {
      url = "https://blocklistproject.github.io/Lists/ads.txt";
      flake = false;
    };
    malware = {
      url = "https://blocklistproject.github.io/Lists/malware.txt";
      flake = false;
    };
    oisd-big = {
      url = "https://big.oisd.nl/";
      flake = false;
    };
    oisd-small = {
      url = "https://small.oisd.nl/";
      flake = false;
    };
    phishing = {
      url = "https://blocklistproject.github.io/Lists/phishing.txt";
      flake = false;
    };
    ransomware = {
      url = "https://blocklistproject.github.io/Lists/ransomware.txt";
      flake = false;
    };
    tracking = {
      url = "https://blocklistproject.github.io/Lists/tracking.txt";
      flake = false;
    };
  };

  outputs =
    inputs@{
      nixpkgs,
      ...
    }:
    let
      mkHost =
        hostname: system:
        let
          hostModule = import ./hosts/${hostname}/configuration.nix;

          isoModule = { modulesPath, ... }: {
            imports = [
              (modulesPath + "/installer/cd-dvd/installation-cd-minimal.nix")
            ];
          };

          # Choisir la source nixpkgs (stable/unstable) declaree par le host,
          # en evaluant uniquement son module de configuration (lecture seule)
          # avant l'instanciation du systeme.
          nixpkgsChoice =
            (nixpkgs.lib.evalModules {
              modules = [
                { _module.check = false; }
                hostModule
              ];
              specialArgs = inputs;
            }).config.host.nixpkgs;

          nixpkgsInput = if nixpkgsChoice == "unstable" then inputs.nixpkgs-unstable else nixpkgs;
        in
        nixpkgsInput.lib.nixosSystem {
          inherit system;
          specialArgs =
            inputs
            // {
              inherit inputs;
            }
            // (if nixpkgsChoice == "unstable" then { home-manager = inputs.home-manager-unstable; } else { });
          modules =
            if hostname == "greep-nixos-live" then
              [
                isoModule
                ./nixosModules/default.nix
                ./hosts/${hostname}/default.nix
                ./homeModules/homemanager.nix
              ]
            else if hostname == "greep-nixos-live-mini" then
              # ISO d'installation minimale : pas de nixosModules/default.nix
              # (desktop, virtualisation, ...) ni de home-manager.
              [
                isoModule
                ./hosts/${hostname}/default.nix
              ]
            else
              [
                ./nixosModules/default.nix
                ./hosts/${hostname}/default.nix
                ./homeModules/homemanager.nix
              ];
        };

      hosts = {
        "jax" = "x86_64-linux";
        "pomni" = "x86_64-linux";
        "jax-desktop-vm" = "x86_64-linux";
        "jax-server-vm" = "x86_64-linux";
        "jax-wsl" = "x86_64-linux";
        "vigor" = "x86_64-linux";
        "varian" = "aarch64-linux";
        "billcipher" = "x86_64-linux";
        "zooble" = "x86_64-linux";
        "greep-nixos-live" = "x86_64-linux";
        "greep-nixos-live-mini" = "x86_64-linux";
      };
    in
    {
      nixosConfigurations = builtins.mapAttrs (host: system: mkHost host system) hosts;
    };
}
