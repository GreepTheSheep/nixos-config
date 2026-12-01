{
  config,
  lib,
  ...
}:

let
  cfg = config.homeManager.applications.communication.discord;
in
{
  options.homeManager = {
    applications.communication.discord = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        example = true;
        description = "Enable Discord.";
      };

      useVesktop = lib.mkOption {
        type = lib.types.bool;
        default = false;
        example = true;
        description = "Use Vesktop instread of Discord.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    programs = {
      discord = {
        enable = cfg.enable && !cfg.useVesktop;
        # The nixpkgs build is fixed: stop Discord from auto-updating its
        # modules at runtime (otherwise it breaks out of the Nix store).
        settings.SKIP_MODULE_UPDATE = true;
      };
      vesktop.enable = cfg.enable && cfg.useVesktop;
    };
  };
}
