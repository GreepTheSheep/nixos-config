{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.host = {
    containers.n8n = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Enable n8n container for this host";
      };
    };
  };

  config =
    let
      user = config.nixos.system.user.defaultuser.name;
      home = config.users.users."${user}".home;
      directory = "${home}/docker-containers/n8n";
      caddySiteDirectory = "${home}/docker-containers/caddy/sites";
    in
    lib.mkIf config.host.containers.n8n.enable {
      systemd.tmpfiles.rules = lib.mkMerge [
        [
          "d ${directory} 0755 ${user} users"
          "d ${directory}/data 0755 ${user} users"
          "d ${directory}/workflow-scratch 0755 ${user} users"
        ]
        (lib.mkIf config.host.containers.caddy.enable [
          "C+ ${caddySiteDirectory}/n8n.caddy 0755 ${user} users - ${pkgs.writeText "n8n.caddy" ''
            n8n.greep.fr {
              import error-handler
              import hsts

              vars {
                websiteName "N8N"
              }

              #error 503 # Maintenance

              reverse_proxy n8n:5678 {
                fail_duration 30s
                unhealthy_status 503
              }
            }
          ''}"
        ])
      ];

      # N8N_ENCRYPTION_KEY protege tous les credentials des workflows : la
      # reprendre a l'identique de l'ancien deploiement, sinon l'instance
      # demarre mais les identifiants stockes deviennent illisibles.
      sops.secrets = {
        "docker/n8n/smtp-password" = { };
        "docker/n8n/encryption-key" = { };
      };

      sops.templates."n8n.env".content = ''
        N8N_SMTP_PASS=${config.sops.placeholder."docker/n8n/smtp-password"}
        N8N_ENCRYPTION_KEY=${config.sops.placeholder."docker/n8n/encryption-key"}
      '';

      virtualisation.oci-containers.containers.n8n = {
        image = "docker.n8n.io/n8nio/n8n";
        volumes = [
          "${directory}/data:/home/node/.n8n"
          "${directory}/workflow-scratch:/home/node/.n8n-files/workflow_scratch"
        ];
        environmentFiles = [
          config.sops.templates."n8n.env".path
        ];
        environment = {
          TZ = "Europe/Paris";
          GENERIC_TIMEZONE = "Europe/Paris";
          N8N_HOST = "n8n.greep.fr";
          N8N_PROTOCOL = "https";
          N8N_PORT = "5678";
          N8N_PROXY_HOPS = "1";
          WEBHOOK_URL = "https://n8n.greep.fr/";
          N8N_SMTP_HOST = "mailserver";
          N8N_SMTP_PORT = "465";
          N8N_SMTP_USER = "n8n@greep.fr";
          N8N_METRICS = "true";
          N8N_DEFAULT_BINARY_DATA_MODE = "filesystem";
          N8N_ENFORCE_SETTINGS_FILE_PERMISSIONS = "true";
          N8N_PAYLOAD_SIZE_MAX = "64";
          N8N_FORMDATA_FILE_SIZE_MAX = "100";
          EXECUTIONS_DATA_PRUNE = "true";
          EXECUTIONS_DATA_MAX_AGE = "72";
          EXECUTIONS_DATA_PRUNE_MAX_COUNT = "50";
        };
        # 1.5G comme dans l'ancien deploiement, n8n n'a pas besoin de plus.
        extraOptions = [
          "--memory"
          "1536m"
        ];
        networks = [
          "caddy-bridge"
          "mailserver"
        ];
        dependsOn = [
          "caddy"
        ];
      };
    };
}
