{ config, lib, ... }:

{
  options.nixos = {
    system.firewall = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        example = true;
        description = "Enable network firewall.";
      };

      extraAllowedTCPPorts = lib.mkOption {
        type = lib.types.listOf lib.types.port;
        default = [ ];
        example = [
          80
          443
        ];
        description = "A list of extra allowed TCP ports.";
      };

      extraAllowedUDPPorts = lib.mkOption {
        type = lib.types.listOf lib.types.port;
        default = [ ];
        example = [
          7777
        ];
        description = "A list of extra allowed UDP ports.";
      };

      # Plages from/to pour les services qui publient un intervalle et pas une
      # liste de ports fixe (ex. les serveurs Trackmania spawnes par CMM).
      extraAllowedTCPPortRanges = lib.mkOption {
        type = lib.types.listOf (
          lib.types.submodule {
            options = {
              from = lib.mkOption { type = lib.types.port; };
              to = lib.mkOption { type = lib.types.port; };
            };
          }
        );
        default = [ ];
        example = [
          {
            from = 2350;
            to = 2400;
          }
        ];
        description = "A list of extra allowed TCP port ranges.";
      };

      extraAllowedUDPPortRanges = lib.mkOption {
        type = lib.types.listOf (
          lib.types.submodule {
            options = {
              from = lib.mkOption { type = lib.types.port; };
              to = lib.mkOption { type = lib.types.port; };
            };
          }
        );
        default = [ ];
        example = [
          {
            from = 2350;
            to = 2400;
          }
        ];
        description = "A list of extra allowed UDP port ranges.";
      };
    };
  };

  config = lib.mkIf config.nixos.system.firewall.enable {
    networking.firewall = {
      enable = true;
      allowPing = true;

      allowedTCPPorts = config.nixos.system.firewall.extraAllowedTCPPorts;

      allowedUDPPorts = [
        9 # Wake-on-LAN
      ]
      ++ config.nixos.system.firewall.extraAllowedUDPPorts;

      allowedTCPPortRanges = config.nixos.system.firewall.extraAllowedTCPPortRanges;
      allowedUDPPortRanges = config.nixos.system.firewall.extraAllowedUDPPortRanges;
    };
  };
}
