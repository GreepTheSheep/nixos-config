{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.host = {
    containers.seerr = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Enable Seerr container for this host";
      };
    };
  };

  config =
    let
      user = config.nixos.system.user.defaultuser.name;
      home = config.users.users."${user}".home;
      directory = "${home}/docker-containers/seerr";
      caddySiteDirectory = "${home}/docker-containers/caddy/sites";
    in
    lib.mkIf config.host.containers.seerr.enable {
      systemd.tmpfiles.rules = lib.mkMerge [
        [
          "d ${directory} 0755 ${user} users"
          "d ${directory}/seerr-config 0755 ${user} users"
        ]
        (lib.mkIf config.host.containers.caddy.enable [
          "C+ ${caddySiteDirectory}/seerr.caddy 0755 ${config.nixos.system.user.defaultuser.name} users - ${pkgs.writeText "seerr.caddy" ''
            jellyfin-requests.greep.fr {
              import error-handler

              vars {
                websiteName "Demandes Jellyfin"
              }

              import hsts

              #error 503 # Maintenance

              reverse_proxy seerr:5055 {
                fail_duration 30s
                unhealthy_status 503
              }
            }
          ''}"
        ])
      ];

      virtualisation.oci-containers.containers.seerr = {
        # Port 5055
        image = "ghcr.io/seerr-team/seerr";
        volumes = [
          "${directory}/seerr-config:/app/config"
        ];
        environment = {
          TZ = "Europe/Paris";
          LOG_LEVEL = "debug";
        };
        networks = [ "caddy-bridge" ];
        dependsOn = [
          "caddy"
        ];
        extraOptions = [
          "--health-cmd=wget --no-verbose --tries=1 --spider http://localhost:5055/api/v1/status || exit 1"
          "--health-start-period=20s"
          "--health-timeout=3s"
          "--health-interval=15s"
          "--health-retries=3"
        ];
      };
    };
}
