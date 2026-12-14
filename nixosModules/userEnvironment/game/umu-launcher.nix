{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.nixos = {
    userEnvironment.game.umu-launcher = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        example = true;
        description = "Enable umu-launcher.";
      };
    };
  };

  config = lib.mkIf config.nixos.userEnvironment.game.umu-launcher.enable {
    environment.defaultPackages = with pkgs; [
      umu-launcher
    ];
  };
}
