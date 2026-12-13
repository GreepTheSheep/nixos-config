{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.nixos = {
    userEnvironment.wine = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        example = true;
        description = "Enable wine, their full packages and apps that can manage wine.";
      };
    };
  };

  config = lib.mkIf config.nixos.userEnvironment.wine.enable {
    environment.defaultPackages = with pkgs; [
      wine
      winePackages.full
      wine64
      wine64Packages.full
      wine-wayland
      winePackages.waylandFull
      wine64Packages.waylandFull
      winetricks
      cabextract
    ];
  };
}
