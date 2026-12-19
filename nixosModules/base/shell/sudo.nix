{ config, lib, ... }:

{
  options.nixos = {
    base.shell.sudo = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        example = true;
        description = "Enable sudo parameters.";
      };

      useSudo-rs = lib.mkOption {
        type = lib.types.bool;
        default = true;
        example = false;
        description = "Replace the usual sudo to sudo-rs.";
      };
    };
  };

  config = lib.mkIf config.nixos.base.shell.sudo.enable {
    security = {
      sudo.extraRules = [
        {
          users = [ "${config.nixos.system.user.defaultuser.name}" ];
          commands = [
            {
              command = "/run/current-system/sw/bin/nixos-rebuild";
              options = [ "NOPASSWD" ];
            }
            {
              command = "/run/current-system/sw/bin/nh";
              options = [ "NOPASSWD" ];
            }
          ]
          ++ lib.optionals config.nixos.system.nixosvm.enable [
            {
              command = "/opt/nixos-sandbox/result/bin/run-${config.networking.hostName}-vm";
              options = [ "NOPASSWD" ];
            }
          ];
        }
      ];

      sudo-rs = lib.mkIf config.nixos.base.shell.sudo.useSudo-rs {
        enable = true;
        extraRules = config.security.sudo.extraRules;
        wheelNeedsPassword = true;
      };

      sudo.enable = lib.mkForce (!config.nixos.base.shell.sudo.useSudo-rs); # Disable legacy sudo for sudo-rs
    };

    environment.variables.SUDO_PROMPT = lib.mkIf config.nixos.base.shell.sudo.useSudo-rs "%u@%h -> %U@%h";
  };
}
