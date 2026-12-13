{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.homeManager = {
    applications.development.rscode = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        example = true;
        description = "Enable RSCode, Visual Studio Code, rebuilt in Rust.";
      };
    };
  };

  config = lib.mkIf config.homeManager.applications.development.rscode.enable {
    home.packages = with pkgs; [
      nur.repos.Greep.rscode
    ];
  };
}
