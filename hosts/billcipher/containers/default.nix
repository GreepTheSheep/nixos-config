{ config, lib, ... }:

{
  imports = [
    ./backrest.nix
    ./caddy.nix
    ./crowdsec.nix
    ./gitea.nix
    ./grafana.nix
    ./jessie-dam-portfolio.nix
    ./mailserver.nix
    ./n8n.nix
    ./privatebin.nix
    ./prometheus.nix
    ./tm-cmm.nix
    ./uptime-kuma.nix
    ./vaultwarden.nix
    ./watchtower.nix
    ./wikijs.nix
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
      backrest.enable = true;
      caddy.enable = true;
      cmm.enable = true;
      crowdsec.enable = true;
      gitea.enable = true;
      grafana.enable = true;
      jessie-dam-portfolio.enable = true;
      mailserver.enable = true;
      n8n.enable = true;
      privatebin.enable = true;
      prometheus.enable = true;
      kuma.enable = true;
      vaultwarden.enable = true;
      watchtower.enable = true;
      wikijs.enable = true;
    };
  };
}
