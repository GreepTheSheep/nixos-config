{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.nixos = {
    system.cloudmount = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        example = true;
        description = "Enable mounting of Greep Cloud.";
      };
      useLocalAddress = lib.mkOption {
        type = lib.types.bool;
        default = false;
        example = true;
        description = "Use local address of Greep Cloud.";
      };
    };
  };

  config = lib.mkIf config.nixos.system.cloudmount.enable {
    services.davfs2.enable = true;
    environment.systemPackages = [ pkgs.davfs2 ];

    sops.secrets."nextcloud/password" = { };

    environment.etc."davfs2/secrets".source = config.sops.templates."davfs2-secrets".path;

    sops.templates."davfs2-secrets" = {
      content = ''
        ${lib.optionalString config.nixos.system.cloudmount.useLocalAddress "http://192.168.1.55:8001"}${
          lib.optionalString (!config.nixos.system.cloudmount.useLocalAddress) "https://cloud.greep.fr"
        }/remote.php/webdav/ greep ${config.sops.placeholder."nextcloud/password"}
      '';
      mode = "0600";
    };

    systemd = {
      # Créer le point de montage
      tmpfiles.rules = [
        "d /mnt/cloud 0755 ${config.nixos.system.user.defaultuser.name} users -"
      ];

      # Unité de montage : pas de wantedBy, elle n'est démarrée qu'à la demande
      # par l'automount (mnt-cloud.automount). Un démarrage au boot/switch
      # échouerait si le serveur est injoignable.
      mounts = [
        {
          description = "Nextcloud WebDAV Mount";
          what = "${lib.optionalString config.nixos.system.cloudmount.useLocalAddress "http://192.168.1.55:8001"}${
            lib.optionalString (!config.nixos.system.cloudmount.useLocalAddress) "https://cloud.greep.fr"
          }/remote.php/webdav/";
          where = "/mnt/cloud";
          type = "davfs";
          options = "rw,uid=1000,gid=1000";
        }
      ];

      # Automount pour monter à la demande, avec démontage après 60 s d'inactivité
      automounts = [
        {
          description = "Nextcloud WebDAV Automount";
          where = "/mnt/cloud";
          wantedBy = [ "multi-user.target" ];
          automountConfig = {
            TimeoutIdleSec = "60s";
          };
        }
      ];
    };
  };
}
