{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.homeManager.applications.utils.prism-download-manager;

  prism = pkgs.nur.repos.forkprince.prism;

  # Prism's browser native host starts the extracted AppImage binary directly.
  # When that host is launched by an AppImage browser (Helium), it inherits the
  # browser's APPDIR/LD_LIBRARY_PATH and WebKitGTK then cannot find its
  # WebKitNetworkProcess (SIGTRAP in the cookie manager). Always start Prism
  # through the Nix wrapper with a clean AppImage environment.
  prismLaunch = pkgs.writeShellScriptBin "prism-launch" ''
    unset APPDIR APPIMAGE LD_LIBRARY_PATH GIO_EXTRA_MODULES
    exec ${prism}/bin/prism "$@"
  '';
in
{
  options.homeManager = {
    applications.utils.prism-download-manager = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        example = true;
        description = "Enable Prism Download Manager.";
      };

      autoStart = lib.mkOption {
        type = lib.types.bool;
        default = true;
        example = false;
        description = "Start Prism at login through its Nix wrapper.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [
      prism
      prismLaunch
    ];

    # Used by the browser integration host when it has to start Prism itself
    # (for example a download captured while Prism is closed).
    home.sessionVariables.PRISM_APP_PATH = "${prismLaunch}/bin/prism-launch";

    systemd.user.services.prism = lib.mkIf cfg.autoStart {
      Unit = {
        Description = "Prism download manager";
        After = [ "graphical-session.target" ];
        PartOf = [ "graphical-session.target" ];
      };

      Service = {
        ExecStart = "${prismLaunch}/bin/prism-launch --background";
        Restart = "on-failure";
        RestartSec = 5;
      };

      Install.WantedBy = [ "graphical-session.target" ];
    };
  };
}
