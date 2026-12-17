{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.host = {
    containers.cmm = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Enable the Trackmania Community Matchmaking stack for this host";
      };

      # Le backend ne publie pas une liste fixe de ports : il cree un conteneur
      # par serveur Trackmania et mappe 2350/tcp+udp du conteneur sur
      # tmServers.serverPort (src/Models/TMServerModel.js). La plage doit donc
      # couvrir toutes les valeurs presentes en base, prod et staging.
      tmServerPortRange = lib.mkOption {
        type = lib.types.submodule {
          options = {
            from = lib.mkOption {
              type = lib.types.port;
              default = 2350;
              description = "First port published by the spawned Trackmania servers.";
            };
            to = lib.mkOption {
              type = lib.types.port;
              default = 2400;
              description = "Last port published by the spawned Trackmania servers.";
            };
          };
        };
        default = { };
        description = "Port range opened for the Trackmania servers spawned by the backend.";
      };
    };
  };

  config =
    let
      user = config.nixos.system.user.defaultuser.name;
      home = config.users.users."${user}".home;
      directory = "${home}/docker-containers/tm-cmm";
      network = "tm-cmm-master-stack";
      prodDirectory = "${directory}/data/prod";
      stagingDirectory = "${directory}/data/staging";
      caddySiteDirectory = "${home}/docker-containers/caddy/sites";
    in
    lib.mkIf config.host.containers.cmm.enable {
      systemd.services.create-tm-cmm-network = {
        description = "Create ${network} docker network";
        after = [ "docker.service" ];
        before = [ "docker-tm-cmm-mariadb.service" ];
        wantedBy = [ "docker-tm-cmm-mariadb.service" ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = "${pkgs.bash}/bin/bash -c '${pkgs.docker}/bin/docker network create ${network} || true'";
        };
      };

      # Les maps sont bind-montees dans les conteneurs Trackmania a partir du
      # chemin hote TM_MAPS_PATH, donc le repertoire doit exister sur l'hote et
      # etre rempli (CMM/ sous-dossier des maps du mode de jeu).
      systemd.tmpfiles.rules = lib.mkMerge [
        [
          "d ${directory} 0755 ${user} users"
          "d ${prodDirectory} 0755 ${user} users"
          "d ${directory}/data/mariadb 0755 ${user} users"
          "d ${prodDirectory}/logs 0755 ${user} users"
          "d ${prodDirectory}/redis 0755 ${user} users"
          "d ${prodDirectory}/server-maps 0755 ${user} users"
          "d ${stagingDirectory} 0755 ${user} users"
          "d ${stagingDirectory}/logs 0755 ${user} users"
          "d ${stagingDirectory}/redis 0755 ${user} users"
          "d ${stagingDirectory}/server-maps 0755 ${user} users"
        ]
        (lib.mkIf config.host.containers.caddy.enable [
          "C+ ${caddySiteDirectory}/tm-cmm.caddy 0755 ${config.nixos.system.user.defaultuser.name} users - ${pkgs.writeText "tm-cmm.caddy" ''
            trackmaniacommunitymatchmaking.com {
              redir https://openplanet.dev/plugin/cmm
            }

            staging.trackmaniacommunitymatchmaking.com {
              route {
                crowdsec
              }

              import hsts

              reverse_proxy tm-cmm-server-staging:3000
            }

            prod.trackmaniacommunitymatchmaking.com {
              route {
                crowdsec
              }

              import hsts

              reverse_proxy tm-cmm-server-production:3000
            }
          ''}"

          "C+ ${caddySiteDirectory}/layer4/tm-cmm.caddy 0755 ${config.nixos.system.user.defaultuser.name} users - ${pkgs.writeText "layer4-tm-cmm.caddy" ''
            @cmm-staging tls sni staging.trackmaniacommunitymatchmaking.com
            route @cmm-staging {
              tls {
                connection_policy {
                  alpn http/1.1
                }
              }
              proxy tm-cmm-server-staging:3000 {
                proxy_protocol v1
              }
            }

            @cmm-prod tls sni prod.trackmaniacommunitymatchmaking.com
            route @cmm-prod {
              tls {
                connection_policy {
                  alpn http/1.1
                }
              }
              proxy tm-cmm-server-production:3000 {
                proxy_protocol v1
              }
            }
          ''}"
        ])
      ];

      # Le firewall doit couvrir la plage : sans elle, les joueurs ne peuvent
      # pas rejoindre les serveurs Trackmania spawnes.
      nixos.system.firewall = {
        extraAllowedTCPPortRanges = [ config.host.containers.cmm.tmServerPortRange ];
        extraAllowedUDPPortRanges = [ config.host.containers.cmm.tmServerPortRange ];
      };

      sops = {
        secrets = {
          "docker/tm-cmm/db-root-password" = { };
          "docker/tm-cmm/db-password" = { };
          "docker/tm-cmm/db-staging-password" = { };
          "docker/tm-cmm/redis-password" = { };
          "docker/tm-cmm/openplanet-secret" = { };
          "docker/tm-cmm/dev-token" = { };
          "docker/tm-cmm/tm-dev-account-id" = { };
          "docker/tm-cmm/metrics-password" = { };
          "docker/tm-cmm/registry-password" = { };
        };

        templates = {
          "tm-cmm-db.env".content = ''
            MYSQL_ROOT_PASSWORD=${config.sops.placeholder."docker/tm-cmm/db-root-password"}
          '';
          "tm-cmm-prod.env".content = ''
            DB_PASSWORD=${config.sops.placeholder."docker/tm-cmm/db-password"}
            REDIS_PASSWORD=${config.sops.placeholder."docker/tm-cmm/redis-password"}
            OPENPLANET_SECRET=${config.sops.placeholder."docker/tm-cmm/openplanet-secret"}
            DEV_TOKEN=${config.sops.placeholder."docker/tm-cmm/dev-token"}
            TM_DEV_ACCOUNT_ID=${config.sops.placeholder."docker/tm-cmm/tm-dev-account-id"}
            METRICS_PASS=${config.sops.placeholder."docker/tm-cmm/metrics-password"}
            CONTROLLER_REGISTRY_PASS=${config.sops.placeholder."docker/tm-cmm/registry-password"}
          '';
          "tm-cmm-staging.env".content = ''
            DB_PASSWORD=${config.sops.placeholder."docker/tm-cmm/db-staging-password"}
            REDIS_PASSWORD=${config.sops.placeholder."docker/tm-cmm/redis-password"}
            OPENPLANET_SECRET=${config.sops.placeholder."docker/tm-cmm/openplanet-secret"}
            DEV_TOKEN=${config.sops.placeholder."docker/tm-cmm/dev-token"}
            TM_DEV_ACCOUNT_ID=${config.sops.placeholder."docker/tm-cmm/tm-dev-account-id"}
            METRICS_PASS=${config.sops.placeholder."docker/tm-cmm/metrics-password"}
            CONTROLLER_REGISTRY_PASS=${config.sops.placeholder."docker/tm-cmm/registry-password"}
          '';
        };
      };

      virtualisation.oci-containers.containers = {
        "tm-cmm-mariadb" = {
          image = "mariadb:lts";
          environmentFiles = [
            config.sops.templates."tm-cmm-db.env".path
          ];
          cmd = [
            "--transaction-isolation=READ-COMMITTED"
            "--log-bin=binlog"
            "--binlog-format=ROW"
            "--innodb-lock-wait-timeout=86400"
            "--character-set-server=utf8mb4"
            "--collation-server=utf8mb4_bin"
          ];
          volumes = [
            "${directory}/data/mariadb:/var/lib/mysql"
          ];
          networks = [ network ];
        };

        "tm-cmm-phpmyadmin" = {
          image = "phpmyadmin";
          environment = {
            PMA_HOST = "tm-cmm-mariadb";
            PMA_PORT = "3306";
            PMA_ABSOLUTE_URI = "https://billcipher.greep.fr/tm-cmm-db/";
          };
          networks = [
            "caddy-bridge"
            network
          ];
          dependsOn = [
            "tm-cmm-mariadb"
            "caddy"
          ];
        };

        "tm-cmm-redis-production" = {
          image = "redis:7-alpine";
          cmd = [
            "redis-server"
            "--appendonly"
            "yes"
          ];
          volumes = [
            "${prodDirectory}/redis:/data"
          ];
          networks = [ network ];
        };

        "tm-cmm-redis-staging" = {
          image = "redis:7-alpine";
          cmd = [
            "redis-server"
            "--appendonly"
            "yes"
          ];
          volumes = [
            "${stagingDirectory}/redis:/data"
          ];
          networks = [ network ];
        };

        "tm-cmm-server-production" = {
          image = "git.greep.fr/greep/tm-cmm-api/backend:latest";
          login = {
            registry = "git.greep.fr";
            username = "greep";
            passwordFile = config.sops.secrets."docker/tm-cmm/registry-password".path;
          };
          environmentFiles = [
            config.sops.templates."tm-cmm-prod.env".path
          ];
          environment = {
            NODE_ENV = "production";
            DB_HOST = "tm-cmm-mariadb";
            DB_NAME = "cmm";
            DB_USER = "cmm";
            REDIS_HOST = "tm-cmm-redis-production";
            REDIS_PORT = "6379";
            TM_MAPS_PATH = "${prodDirectory}/server-maps";
            # Le backend spawne des conteneurs via le socket de l'hote.
            DOCKER_FORCE_PULL_CONTROLLER = "true";
            # Derriere Caddy puis Cloudflare : couvrir les sous-reseaux docker,
            # dont le /16 attribue a caddy-bridge sur cette machine.
            TRUST_PROXY = "172.16.0.0/12";
          };
          volumes = [
            "/var/run/docker.sock:/var/run/docker.sock"
            "${prodDirectory}/logs:/server/logs"
          ];
          networks = [
            "caddy-bridge"
            network
          ];
          dependsOn = [
            "tm-cmm-mariadb"
            "tm-cmm-redis-production"
            "caddy"
          ];
        };

        "tm-cmm-server-staging" = {
          image = "git.greep.fr/greep/tm-cmm-api/backend:staging";
          login = {
            registry = "git.greep.fr";
            username = "greep";
            passwordFile = config.sops.secrets."docker/tm-cmm/registry-password".path;
          };
          environmentFiles = [
            config.sops.templates."tm-cmm-staging.env".path
          ];
          environment = {
            NODE_ENV = "production";
            DB_HOST = "tm-cmm-mariadb";
            DB_NAME = "cmm-staging";
            DB_USER = "cmm-staging";
            REDIS_HOST = "tm-cmm-redis-staging";
            REDIS_PORT = "6379";
            TM_MAPS_PATH = "${stagingDirectory}/server-maps";
            DOCKER_FORCE_PULL_CONTROLLER = "true";
            TRUST_PROXY = "172.16.0.0/12";
          };
          volumes = [
            "/var/run/docker.sock:/var/run/docker.sock"
            "${stagingDirectory}/logs:/server/logs"
          ];
          networks = [
            "caddy-bridge"
            network
          ];
          dependsOn = [
            "tm-cmm-mariadb"
            "tm-cmm-redis-staging"
            "caddy"
          ];
        };
      };
    };
}
