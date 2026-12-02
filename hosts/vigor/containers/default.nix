{ config, lib, ... }:

{
  imports = [
    ./arr.nix
    ./backrest.nix
    ./caddy.nix
    ./cf-ddns.nix
    ./crowdsec.nix
    ./deemix.nix
    ./h5ai.nix
    ./immich.nix
    ./jellyfin.nix
    ./nextcloud.nix
    ./prometheus.nix
    ./qbittorrent.nix
    ./seerr.nix
    ./tangled-discord-bot-rust.nix
    ./tangled-discord-bot.nix
    ./watchtower.nix
    ./wireguard-server.nix
  ];

  options.host = {
    containers = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Enable Docker containers for this host";
      };
    };
  };

  config = lib.mkIf (config.host.containers.enable && config.nixos.virtualisation.docker.enable) {
    systemd.tmpfiles.rules = [
      "d ${
        config.users.users."${config.nixos.system.user.defaultuser.name}".home
      }/docker-containers 0755 ${config.nixos.system.user.defaultuser.name} users"
    ];

    host.containers = {
      arr.enable = true;
      backrest.enable = true;
      caddy.enable = true;
      cfddns.enable = true;
      crowdsec.enable = true;
      deemix.enable = true;
      h5ai.enable = true;
      immich = {
        enable = true;
        enableGPU = true;
      };
      jellyfin = {
        enable = true;
        enableGPU = true;
        enableWebRadio = true;
      };
      nextcloud.enable = true;
      prometheus = {
        enable = true;
        enableDgcmExporter = true;
      };
      qbittorrent = {
        enable = true;
        enableXseed = true;
      };
      seerr.enable = true;
      tangled-discord-bot-rust.enable = true;
      tangled-discord-bot.enable = true;
      watchtower.enable = true;
      wireguard-server.enable = true;
    };
  };
}
