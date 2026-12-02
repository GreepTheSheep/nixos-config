{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.host = {
    containers.jessie-dam-portfolio = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Enable Jessie Dam portfolio container for this host";
      };
    };
  };

  config =
    let
      user = config.nixos.system.user.defaultuser.name;
      home = config.users.users."${user}".home;
      directory = "${home}/docker-containers/jessie-dam-portfolio";
      caddySiteDirectory = "${home}/docker-containers/caddy/sites";

      phpConfig = (pkgs.formats.iniWithGlobalSection { }).generate "php_conf_custom.ini" {
        globalSection = {
          upload_max_filesize = "100M";
          post_max_size = "100M";
          memory_limit = "512M";
        };
      };
    in
    lib.mkIf config.host.containers.jessie-dam-portfolio.enable {
      systemd.tmpfiles.rules = lib.mkMerge [
        [
          "d ${directory} 0755 ${user} users"
          "C+ ${directory}/php_conf_custom.ini 0755 ${user} users - ${phpConfig}"
          "d ${directory}/db 0755 ${user} users"
          "d ${directory}/wordpress 0755 ${user} users"
        ]
        (lib.mkIf config.host.containers.caddy.enable [
          "C+ ${caddySiteDirectory}/jessie-dam.caddy 0755 ${user} users - ${pkgs.writeText "jessie-dam.caddy" ''
            jessie-dam.fr {
              route {
                crowdsec
              }
              import hsts
              reverse_proxy jessie-dam-wordpress:80 {
                fail_duration 30s
                unhealthy_status 503
              }
            }
            www.jessie-dam.fr {
              redir https://jessie-dam.fr{uri} permanent
            }
          ''}"
        ])
      ];

      sops.secrets = {
        "docker/jessie-dam-portfolio/wordpress-db-name" = { };
        "docker/jessie-dam-portfolio/wordpress-db-password" = { };
        "docker/jessie-dam-portfolio/wordpress-db-rootpassword" = { };
      };

      sops.templates = {
        "jessie-dam-portfolio.env".content = ''
          WORDPRESS_DB_USER=${config.sops.placeholder."docker/jessie-dam-portfolio/wordpress-db-name"}
          WORDPRESS_DB_NAME=${config.sops.placeholder."docker/jessie-dam-portfolio/wordpress-db-name"}
          WORDPRESS_DB_PASSWORD=${config.sops.placeholder."docker/jessie-dam-portfolio/wordpress-db-password"}
        '';
        "jessie-dam-portfolio-mariadb.env".content = ''
          MYSQL_ROOT_PASSWORD=${
            config.sops.placeholder."docker/jessie-dam-portfolio/wordpress-db-rootpassword"
          }
          MYSQL_PASSWORD=${config.sops.placeholder."docker/jessie-dam-portfolio/wordpress-db-password"}
          MYSQL_DATABASE=${config.sops.placeholder."docker/jessie-dam-portfolio/wordpress-db-name"}
          MYSQL_USER=${config.sops.placeholder."docker/jessie-dam-portfolio/wordpress-db-name"}
        '';
      };

      systemd.services.create-jessie-dam-portfolio-network-network = {
        description = "Create jessie-dam-portfolio-network docker network";
        after = [ "docker.service" ];
        before = [ "docker-jessie-dam-portfolio-mariadb.service" ];
        wantedBy = [ "docker-jessie-dam-portfolio-mariadb.service" ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = "${pkgs.bash}/bin/bash -c '${pkgs.docker}/bin/docker network create jessie-dam-portfolio-network || true'";
        };
      };

      virtualisation.oci-containers.containers = {
        "jessie-dam-portfolio-mariadb" = {
          image = "mariadb:lts";
          volumes = [
            "${directory}/db:/var/lib/mysql"
          ];
          environmentFiles = [
            config.sops.templates."jessie-dam-portfolio-mariadb.env".path
          ];
          environment = {
            TZ = "Europe/Paris";
          };
          networks = [
            "jessie-dam-portfolio-network"
          ];
          cmd = [
            "--transaction-isolation=READ-COMMITTED"
            "--log-bin=binlog"
            "--binlog-format=ROW"
            "--innodb-lock-wait-timeout=86400"
            "--character-set-server=utf8mb4"
            "--collation-server=utf8mb4_bin"
          ];
        };

        jessie-dam-portfolio = {
          image = "wordpress";
          volumes = [
            "${directory}/wordpress:/var/www/html"
            "${directory}/php_conf_custom.ini:/usr/local/etc/php/conf.d/custom.ini:ro"
          ];
          environmentFiles = [
            config.sops.templates."jessie-dam-portfolio.env".path
          ];
          environment = {
            TZ = "Europe/Paris";
            PHP_MEMORY_LIMIT = "1G";
            PHP_UPLOAD_LIMIT = "90M";
          };
          extraOptions = [
            "--health-cmd=curl --silent --fail http://localhost:80"
            "--health-start-period=20s"
            "--health-timeout=3s"
            "--health-interval=15s"
            "--health-retries=3"
          ];
          networks = [
            "caddy-bridge"
            "jessie-dam-portfolio-network"
          ];
          dependsOn = [
            "jessie-dam-portfolio-mariadb"
            "caddy"
          ];
        };
      };
    };
}
