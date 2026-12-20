{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.nixos = {
    system.nixos = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        example = true;
        description = "Enable the default NixOS settings.";
      };

      garbageCollect = lib.mkOption {
        type = lib.types.bool;
        default = false;
        example = true;
        description = "Whether to enable automatic garbage collection.";
      };
    };
  };

  config = lib.mkIf config.nixos.system.nixos.enable {
    sops = {
      secrets."github/api-token" = { };

      templates."nix-netrc".content = ''
        machine api.github.com
          login GreepTheSheep
          password ${config.sops.placeholder."github/api-token"}
      '';
    };

    nixpkgs.config.allowUnfree = true;

    programs = {
      nix-ld.enable = true;
      command-not-found.enable = false;
      nix-index.enable = true;
    };

    system.autoUpgrade.enable = false;

    nix = {
      settings = {
        trusted-users = [ config.nixos.system.user.defaultuser.name ];
        auto-optimise-store = true;
        experimental-features = [
          "nix-command"
          "flakes"
        ];
        sandbox = true;

        substituters = [
          "https://cache.nixos.org"
          "https://nix-community.cachix.org"
          "https://greep.cachix.org"
          "https://cache.thalheim.io"
        ];
        trusted-substituters = [
          "https://cache.nixos.org"
          "https://nix-community.cachix.org"
          "https://greep.cachix.org"
          "https://cache.thalheim.io"
        ];
        trusted-public-keys = [
          "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
          "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
          "greep.cachix.org-1:kudaUbGdH4lVKyabEF2FBkc16vta/6fWKu4W1mceiVU="
          "cache.thalheim.io-1:R7msbosLEZKrxk/lKxf9BTjOOH7Ax3H0Qj0/6wiHOgc="
        ];

        show-trace = true;
        netrc-file = "/run/secrets/rendered/nix-netrc";
        tarball-ttl = 86400;
        http-connections = 8;
        filetransfer-retry-attempts = 8;
        filetransfer-retry-delay-rate-limited = 10000;
      };

      gc = {
        automatic = config.nixos.system.nixos.garbageCollect;
        dates = "weekly";
        options = "--delete-older-than 14d";
      };
    };

    system.stateVersion = "26.11";

    environment.systemPackages = with pkgs; [
      nix-output-monitor
      nix-prefetch
      nixos-generators
    ];
  };
}
