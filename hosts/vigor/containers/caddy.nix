{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.host = {
    containers.caddy = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Enable Caddy container for this host";
      };
    };
  };

  config =
    let
      directory = "${
        config.users.users."${config.nixos.system.user.defaultuser.name}".home
      }/docker-containers/caddy";
    in
    lib.mkIf config.host.containers.caddy.enable {
      sops.secrets = {
        "docker/caddy/cloudflare-acme-dns-apikey" = { };
        "gitea/registry-password" = { };
      };

      sops.templates."caddy-extraconf-cloudflare-acme".content = ''
        acme_dns cloudflare ${config.sops.placeholder."docker/caddy/cloudflare-acme-dns-apikey"}
      '';

      systemd.tmpfiles.rules = [
        "d ${directory} 0755 ${config.nixos.system.user.defaultuser.name} users"
        "d ${directory}/caddy-data 0755 ${config.nixos.system.user.defaultuser.name} users"
        "d ${directory}/sites 0755 ${config.nixos.system.user.defaultuser.name} users"
        "d ${directory}/extra-config 0755 ${config.nixos.system.user.defaultuser.name} users"

        "C+ ${directory}/extra-config/cloudflare-acme.caddy 0755 ${config.nixos.system.user.defaultuser.name} users - ${
          config.sops.templates."caddy-extraconf-cloudflare-acme".path
        }"

        "C+ ${directory}/sites/vigor.caddy 0755 ${config.nixos.system.user.defaultuser.name} users - ${pkgs.writeText "vigor.caddy" ''
          4.vigor.greep.fr, 6.vigor.greep.fr, vigor.greep.fr {
            import error-handler
            ${lib.optionalString config.host.containers.arr.enable ''
              redir /prowlarr /prowlarr/
              handle /prowlarr/* {
                vars {
                  websiteName "Prowlarr"
                }

                #error 503 # Maintenance

                reverse_proxy prowlarr:9696 {
                  fail_duration 30s
                  unhealthy_status 503
                }
              }

              redir /radarr /radarr/
              handle /radarr/* {
                vars {
                  websiteName "Radarr"
                }

                #error 503 # Maintenance

                reverse_proxy radarr:7878 {
                  fail_duration 30s
                  unhealthy_status 503
                }
              }

              redir /sonarr /sonarr/
              handle /sonarr/* {
                vars {
                  websiteName "Sonarr"
                }

                #error 503 # Maintenance

                reverse_proxy sonarr:8989 {
                  fail_duration 30s
                  unhealthy_status 503
                }
              }
            ''}

            ${lib.optionalString config.host.containers.deemix.enable ''
              redir /deemix /deemix/
              handle_path /deemix/* {
                basic_auth /* {
                  greep $2a$14$X49f8COkyOd76hPzQenzjeyGftOV.gnugkcpjfZmGFMHwtA7HbjUS
                }

                vars {
                  websiteName "Deemix"
                }

                #error 503 # Maintenance

                reverse_proxy deemix:6595 {
                  fail_duration 30s
                  unhealthy_status 503
                }
              }
            ''}

            ${lib.optionalString config.host.containers.qbittorrent.enable ''
              redir /qbit /qbit/
              handle_path /qbit/* {
                vars {
                  websiteName "qBittorrent"
                }

                #error 503 # Maintenance

                reverse_proxy wireguard:8686 {
                  fail_duration 30s
                  unhealthy_status 503
                  header_up Host wireguard:8686
                  header_up X-Forwarded-Host {host}:{hostport}
                  header_up -Origin
                  header_up -Referer
                }
              }
            ''}

            ${lib.optionalString config.host.containers.backrest.enable ''
              redir /backrest /backrest/
              handle_path /backrest/* {
                vars {
                  websiteName "Backrest"
                }

                import hsts

                #error 503 # Maintenance

                reverse_proxy backrest:9898 {
                  fail_duration 30s
                  unhealthy_status 503
                }
              }
            ''}

            ${lib.optionalString config.host.containers.prometheus.enable ''
              redir /node-metrics /node-metrics/
              handle_path /node-metrics/* {
                basic_auth /* {
                  vigor $2a$14$kAfOmNHCCWefnuzdRX9UeeiRHmvcjDg3W8Ko0oSq6wnS6eix.zZ8O
                }

                vars {
                  websiteName "Node Metrics"
                }

                import hsts

                #error 503 # Maintenance

                reverse_proxy node-exporter:9100 {
                  fail_duration 30s
                  unhealthy_status 503
                }
              }
            ''}

            ${lib.optionalString config.host.containers.prometheus.enableDgcmExporter ''
              redir /dgcm-metrics /dgcm-metrics/
              handle_path /dgcm-metrics/* {
                basic_auth /* {
                  vigor $2a$14$kAfOmNHCCWefnuzdRX9UeeiRHmvcjDg3W8Ko0oSq6wnS6eix.zZ8O
                }

                vars {
                  websiteName "DGCM Metrics"
                }

                import hsts

                #error 503 # Maintenance

                reverse_proxy dgcm-exporter:9400  {
                  fail_duration 30s
                  unhealthy_status 503
                }
              }
            ''}

            handle / {
              root * {$TEMPLATES_DIR}/server-motd
              file_server
              rewrite * {labels.2}.html
            }
          }
        ''}"

        "C+ ${directory}/sites/varian.caddy 0755 ${config.nixos.system.user.defaultuser.name} users - ${pkgs.writeText "varian.caddy" ''
          4.varian.greep.fr, 6.varian.greep.fr, varian.greep.fr {
            import error-handler
            handle / {
              root * {$TEMPLATES_DIR}/server-motd
              file_server
              rewrite * {labels.2}.html
            }
          }
        ''}"

        "C+ ${directory}/sites/hermes.caddy 0755 ${config.nixos.system.user.defaultuser.name} users - ${pkgs.writeText "hermes.caddy" ''
          hermes.greep.fr {
            import error-handler
            vars {
              websiteName "Hermes Agent"
            }
            import hsts
            reverse_proxy 192.198.1.56:9120 {
              fail_duration 30s
              unhealthy_status 503
            }
          }
        ''}"
      ];

      systemd.services = {
        caddy-config-refresh = {
          wantedBy = [ "multi-user.target" ];
          before = [ "docker-caddy.service" ];
          serviceConfig.Type = "oneshot";
          script = ''
            rm -f ${directory}/sites/*.caddy ${directory}/sites/layer4/*.caddy ${directory}/extra-config/*.caddy
            ${config.systemd.package}/bin/systemd-tmpfiles --create --prefix ${directory}
          '';
        };

        create-caddy-bridge-network = {
          description = "Create caddy-bridge docker network";
          after = [ "docker.service" ];
          before = [ "docker-caddy.service" ];
          wantedBy = [ "docker-caddy.service" ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStart = "${pkgs.bash}/bin/bash -c '${pkgs.docker}/bin/docker network create caddy-bridge || true'";
          };
        };
      };

      system.activationScripts.caddy-config-refresh = ''
        rm -f ${directory}/sites/*.caddy ${directory}/sites/layer4/*.caddy ${directory}/extra-config/*.caddy
        ${config.systemd.package}/bin/systemd-tmpfiles --create --prefix ${directory}
        ${pkgs.docker}/bin/docker exec -w /etc/caddy caddy caddy reload
      '';

      virtualisation.oci-containers.containers.caddy = {
        image = "git.greep.fr/greep/caddy";
        login = {
          registry = "git.greep.fr";
          username = "greep";
          passwordFile = config.sops.secrets."gitea/registry-password".path;
        };
        hostname = config.networking.hostName;
        user = "1000:100";
        environment = {
          TZ = "Europe/Paris";
        };
        ports = [
          "80:80"
          "80:80/udp"
          "443:443"
          "443:443/udp"
        ];
        volumes = [
          "${directory}/caddy-data:/data/caddy"
          "${directory}/sites:/etc/caddy/sites"
          "${directory}/extra-config:/etc/caddy/config.d"
        ];
        networks = [ "caddy-bridge" ];
        extraOptions = [
          "--security-opt=no-new-privileges:true"
        ];
      };

      nixos.system.firewall = {
        extraAllowedTCPPorts = [
          80
          443
        ];
        extraAllowedUDPPorts = [
          80
          443
        ];
      };
    };
}
