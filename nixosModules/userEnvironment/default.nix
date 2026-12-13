{ config, lib, ... }:

{
  imports = [
    ./config
    ./game
    ./io
    ./non-nix-apps
    ./runtimes

    ./appimage.nix
    ./common.nix
    ./flatpak.nix
    ./fonts.nix
    ./hermes-agent.nix
    ./kdeconnect.nix
    ./samba-client.nix
    ./spotify.nix
    ./wine.nix
  ];

  options.nixos = {
    userEnvironment = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        example = true;
        description = "Enable userEnvironment modules bundle.";
      };
    };
  };

  config = lib.mkIf config.nixos.userEnvironment.enable {
    nixos.userEnvironment = {
      config.enable = true;
      game.enable = lib.mkDefault false;
      io.enable = true;
      non-nix-apps.enable = lib.mkDefault false;
      runtimes.enable = true;

      appimage.enable = true;
      common.enable = true;
      flatpak.enable = lib.mkDefault false;
      fonts.enable = true;
      hermes-agent.enable = lib.mkDefault false;
      kdeconnect.enable = true;
      samba-client.enable = true;
      spotify.enable = lib.mkDefault false;
      wine.enable = lib.mkDefault false;
    };
  };
}
