{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.host = {
    containers.jellyfin = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Enable Jellyfin container for this host";
      };

      enableGPU = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Enable GPU for the Jellyfin container";
      };

      enableWebRadio = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Enable Jellyfin WebRadio container";
      };

      enableDiscordRadio = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Enable Jellyfin Discord Radio container";
      };
    };
  };

  config =
    let
      user = config.nixos.system.user.defaultuser.name;
      home = config.users.users."${user}".home;
      directory = "${home}/docker-containers/jellyfin";
      caddySiteDirectory = "${home}/docker-containers/caddy/sites";

      moviesDirectory = "/mnt/data/movies";
      showsDirectory = "/mnt/data/shows";
      musicDirectory = "/mnt/data/music";
      tvReplaysDirectory = "/mnt/data/tvreplays";
    in
    lib.mkIf config.host.containers.jellyfin.enable {
      systemd.tmpfiles.rules = lib.mkMerge [
        [
          "d ${directory} 0755 ${user} users"
          "d ${directory}/config 0755 ${user} users"
          "d ${directory}/cache 0755 ${user} users"
          "C+ ${directory}/media-bar-list.txt 0755 ${user} users - ${pkgs.writeText "jellyfin-media-bar-list.txt" ''
            home
          ''}"
        ]
        (lib.mkIf config.host.containers.caddy.enable [
          "C+ ${caddySiteDirectory}/jellyfin.caddy 0755 ${config.nixos.system.user.defaultuser.name} users - ${pkgs.writeText "jellyfin.caddy" ''
            jellyfin.greep.fr {
              import error-handler

              vars {
                websiteName "Jellyfin"
              }

              import hsts

              #error 503 # Maintenance

              reverse_proxy jellyfin:8096 {
                fail_duration 30s
                unhealthy_status 503
              }

              @primaryImages {
                path_regexp primaryImages ^/Items/[0-9a-zA-Z-]+/Images/Primary$
              }
              header @primaryImages -Content-Disposition

              basic_auth /metrics* {
                jellyfin $2a$14$kAfOmNHCCWefnuzdRX9UeeiRHmvcjDg3W8Ko0oSq6wnS6eix.zZ8O
              }
            }

            ${lib.optionalString config.host.containers.jellyfin.enableWebRadio ''
              radio.greep.fr {
                import error-handler

                vars {
                  websiteName "WebRadio"
                }

                import hsts

                #error 503 # Maintenance

                reverse_proxy jellyfin-webradio:3000 {
                  fail_duration 30s
                  unhealthy_status 503
                }
              }
            ''}
          ''}"
        ])
      ];

      sops.secrets = {
        "github/registry-token" = { };
        "docker/jellyfin/music-radio-user" = { };
        "docker/jellyfin/music-radio-password" = { };
        "docker/jellyfin/music-radio-discordbot-token" = { };
      };

      sops.templates = {
        "jellyfin-radio.env".content = ''
          JELLYFIN_USERNAME=${config.sops.placeholder."docker/jellyfin/music-radio-user"}
          JELLYFIN_PASSWORD=${config.sops.placeholder."docker/jellyfin/music-radio-password"}
        '';
        "jellyfin-discordbot.env".content = ''
          DISCORD_TOKEN=${config.sops.placeholder."docker/jellyfin/music-radio-discordbot-token"}
        '';
      };

      virtualisation.oci-containers.containers = {
        jellyfin = {
          image = "ghcr.io/jellyfin/jellyfin";
          volumes = [
            "${directory}/config:/config"
            "${directory}/cache:/cache"
            "${directory}/media-bar-list.txt:/jellyfin/jellyfin-web/avatars/list.txt:ro"

            "${moviesDirectory}:/media/films"
            "${showsDirectory}:/media/series"
            "${musicDirectory}:/media/music"
            "${tvReplaysDirectory}:/media/tvreplays"
          ]
          ++ lib.optionals config.host.containers.jellyfin.enableGPU [
            "/dev/nvidia-caps:/dev/nvidia-caps"
            "/dev/nvidia0:/dev/nvidia0"
            "/dev/nvidiactl:/dev/nvidiactl"
            "/dev/nvidia-modeset:/dev/nvidia-modeset"
            "/dev/nvidia-uvm:/dev/nvidia-uvm"
            "/dev/nvidia-uvm-tools:/dev/nvidia-uvm-tools"
          ];
          environment = {
            TZ = "Europe/Paris";
            JELLYFIN_PublishedServerUrl = "https://jellyfin.greep.fr";
            NVIDIA_DRIVER_CAPABILITIES = lib.mkIf config.host.containers.jellyfin.enableGPU "all";
            NVIDIA_VISIBLE_DEVICES = lib.mkIf config.host.containers.jellyfin.enableGPU "all";
          };
          ports = [
            "8096:8096"
            "1900:1900/udp" # DLNA Discovery port
          ];
          networks = [ "caddy-bridge" ];
          extraOptions = lib.mkIf config.host.containers.jellyfin.enableGPU [ "--device=nvidia.com/gpu=all" ];
          dependsOn = [
            "caddy"
          ];
        };

        jellyfin-webradio = lib.mkIf config.host.containers.jellyfin.enableWebRadio {
          image = "ghcr.io/greepthesheep/jellyfin-webradio/jellyfin-webradio";
          login = {
            registry = "ghcr.io";
            username = "greepthesheep";
            passwordFile = config.sops.secrets."github/registry-token".path;
          };
          environment = {
            TZ = "Europe/Paris";
            JELLYFIN_URL = "http://jellyfin:8096";
            JELLYFIN_PUBLIC_URL = "https://jellyfin.greep.fr";
          };
          environmentFiles = [
            config.sops.templates."jellyfin-radio.env".path
          ];
          networks = [ "caddy-bridge" ];
        };

        jellyfin-discordradio = lib.mkIf config.host.containers.jellyfin.enableDiscordRadio {
          image = "ghcr.io/greepthesheep/discord-jellyfin-radio/discord-jellyfin-radio";
          login = {
            registry = "ghcr.io";
            username = "greepthesheep";
            passwordFile = config.sops.secrets."github/registry-token".path;
          };
          environment = {
            TZ = "Europe/Paris";
            JELLYFIN_URL = "http://jellyfin:8096";
            JELLYFIN_PUBLIC_URL = "https://jellyfin.greep.fr";
            OWNER_ID = "330030648456642562";
            VOICE_CHANNEL = "826883497830252606";
          };
          environmentFiles = [
            config.sops.templates."jellyfin-radio.env".path
            config.sops.templates."jellyfin-discordbot.env".path
          ];
          networks = [ "caddy-bridge" ];
        };
      };
    };
}
