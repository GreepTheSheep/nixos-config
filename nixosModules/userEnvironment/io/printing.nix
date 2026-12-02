{
  config,
  lib,
  pkgs,
  ...
}:

{
  imports = [
    ./sane-extra-config.nix
  ];

  options.nixos = {
    userEnvironment.io.printing = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        example = true;
        description = "Enable printing.";
      };
    };
  };

  config = lib.mkIf config.nixos.userEnvironment.io.printing.enable {
    services = {
      printing = {
        enable = true;
        startWhenNeeded = true;
        browsing = true;
        openFirewall = false;
        #drivers = with pkgs; [
        #  cups-kyocera-ecosys-m2x35-40-p2x35-40dnw
        #];
      };

      avahi = {
        enable = true;
        nssmdns4 = true;
        nssmdns6 = true;
        openFirewall = true;
      };

      udev.packages = [ pkgs.sane-airscan ];
      ipp-usb.enable = true;
    };

    hardware.sane = {
      enable = true;
      openFirewall = false;
      extraBackends = [ pkgs.sane-airscan ];
      disabledDefaultBackends = [ "escl" ];
      extraConfig."genesys" = ''
        # Enable Canon 4400F
        # Disabled to prevent possible physical damage due to overheating (#436)
        usb 0x04a9 0x2228
      '';
    };

    users.users."${config.nixos.system.user.defaultuser.name}" = {
      extraGroups = [
        "scanner"
        "lp"
      ];
    };
  };
}
