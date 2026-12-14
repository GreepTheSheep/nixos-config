{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.host = {
    containers.vaultwarden = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Enable Vaultwarden container for this host";
      };
    };
  };

  config =
    let
      user = config.nixos.system.user.defaultuser.name;
      home = config.users.users."${user}".home;
      directory = "${home}/docker-containers/vaultwarden";
      caddySiteDirectory = "${home}/docker-containers/caddy/sites";
    in
    lib.mkIf config.host.containers.vaultwarden.enable {
      systemd.tmpfiles.rules = lib.mkMerge [
        [
          "d ${directory} 0755 ${user} users"
          "d ${directory}/data 0755 ${user} users"
        ]
        (lib.mkIf config.host.containers.caddy.enable [
          "C+ ${caddySiteDirectory}/vaultwarden.caddy 0755 ${config.nixos.system.user.defaultuser.name} users - ${pkgs.writeText "vaultwarden.caddy" ''
            bw.greep.fr {
              import error-handler

              vars {
                websiteName "Vaultwarden"
              }

              #error 503 # Maintenance

              reverse_proxy vaultwarden:80 {
                fail_duration 30s
                unhealthy_status 503
              }
            }
          ''}"
        ])
      ];

      sops.secrets = {
        "docker/vaultwarden/admin-token" = { };
        "docker/vaultwarden/push-installation-id" = { };
        "docker/vaultwarden/push-installation-key" = { };
        "docker/vaultwarden/smtp-username" = { };
        "docker/vaultwarden/smtp-password" = { };
      };

      sops.templates."vaultwarden.env".content = ''
        ADMIN_TOKEN=${config.sops.placeholder."docker/vaultwarden/admin-token"}
        PUSH_INSTALLATION_ID=${config.sops.placeholder."docker/vaultwarden/push-installation-id"}
        PUSH_INSTALLATION_KEY=${config.sops.placeholder."docker/vaultwarden/push-installation-key"}
        SMTP_USERNAME=${config.sops.placeholder."docker/vaultwarden/smtp-username"}
        SMTP_PASSWORD=${config.sops.placeholder."docker/vaultwarden/smtp-password"}
      '';

      virtualisation.oci-containers.containers.vaultwarden = {
        image = "vaultwarden/server";
        volumes = [
          "${directory}/data:/data"
        ];
        environmentFiles = [
          config.sops.templates."vaultwarden.env".path
        ];
        environment = {
          TZ = "Europe/Paris";
          DOMAIN = "https://bw.greep.fr";
          SIGNUPS_ALLOWED = "false";
          PUSH_ENABLED = "true";
          PUSH_RELAY_URI = "https://push.bitwarden.eu";
          PUSH_IDENTITY_URI = "https://push.bitwarden.eu";
          SMTP_HOST = "mailserver";
          SMTP_FROM = "bitwarden@greep.fr";
          SMTP_PORT = "587";
        };
        networks = [
          "caddy-bridge"
        ]
        ++ lib.optional config.host.containers.mailserver.enable "mailserver";
        dependsOn = [
          "caddy"
        ];
      };
    };
}
