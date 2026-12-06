{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.host = {
    containers.mailserver = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Enable docker-mailserver container for this host";
      };
    };
  };

  config =
    let
      user = config.nixos.system.user.defaultuser.name;
      home = config.users.users."${user}".home;
      directory = "${home}/docker-containers/mailserver";
      caddyCertificateDirectory = "${home}/docker-containers/caddy/caddy-data/certificates/acme-v02.api.letsencrypt.org-directory/billcipher.greep.fr";
    in
    lib.mkIf config.host.containers.mailserver.enable {
      systemd.services.create-mailserver-network = {
        description = "Create mailserver docker network";
        before = [ "docker-mailserver.service" ];
        wantedBy = [ "multi-user.target" ];
        after = [ "docker.service" ];
        requires = [ "docker.service" ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = "${pkgs.bash}/bin/bash -c '${pkgs.docker}/bin/docker network create mailserver || true'";
        };
      };

      # L'etat qui compte vraiment : les comptes (postfix-accounts.cf, hashes
      # SHA512-CRYPT), les cles DKIM, les alias et les quotas. Ces fichiers ne
      # sont pas dans sops : ils sont restaures tels quels depuis l'ancien
      # deploiement, sinon les boites et la signature DKIM sont perdues.
      systemd.tmpfiles.rules = [
        "d ${directory} 0755 ${user} users"
        "d ${directory}/mail-data 0700 ${user} users"
        "d ${directory}/mail-state 0700 ${user} users"
        "d ${directory}/mail-logs 0700 ${user} users"
        "d ${directory}/config 0700 ${user} users"
      ];

      sops.secrets = {
        "docker/mailserver/srs-secret" = { };
      };

      # Sur l'ancien VPS Debian il n'y avait pas de firewall, mais billcipher
      # tourne avec nixos.system.firewall : sans ces ports, plus de courrier.
      nixos.system.firewall = {
        extraAllowedTCPPorts = [
          25
          110
          143
          465
          587
          993
          995
        ];
      };

      sops.templates."mailserver.env".content = ''
        SRS_SECRET=${config.sops.placeholder."docker/mailserver/srs-secret"}
      '';

      virtualisation.oci-containers.containers.mailserver = {
        image = "mailserver/docker-mailserver";
        hostname = "billcipher.greep.fr";
        volumes = [
          "${directory}/mail-data:/var/mail/"
          "${directory}/mail-state:/var/mail-state/"
          "${directory}/mail-logs:/var/log/mail/"
          "${directory}/config:/tmp/docker-mailserver/"
          "${caddyCertificateDirectory}:/tmp/dms/custom-certs/:ro"
        ];
        environmentFiles = [
          config.sops.templates."mailserver.env".path
        ];
        environment = {
          TZ = "Europe/Paris";
          SSL_TYPE = "manual";
          SSL_CERT_PATH = "/tmp/dms/custom-certs/billcipher.greep.fr.crt";
          SSL_KEY_PATH = "/tmp/dms/custom-certs/billcipher.greep.fr.key";
          DOVECOT_MAILBOX_FORMAT = "maildir";
          ENABLE_OPENDKIM = "1";
          ENABLE_OPENDMARC = "1";
          ENABLE_POLICYD_SPF = "1";
          ENABLE_POP3 = "1";
          ENABLE_AMAVIS = "1";
          ENABLE_FAIL2BAN = "1";
          ENABLE_QUOTAS = "1";
          ENABLE_CLAMAV = "0";
          ENABLE_RSPAMD = "0";
          ENABLE_SPAMASSASSIN = "0";
          SRS_SENDER_CLASSES = "envelope_sender";
        };
        ports = [
          "25:25"
          "110:110"
          "143:143"
          "465:465"
          "587:587"
          "993:993"
          "995:995"
        ];
        # Fail2ban tourne mais sans NET_ADMIN il ne peut pas poser de regles
        # iptables : meme comportement que l'ancien deploiement, qui loggue
        # sans bannir. Ajouter les capacites si les bans sont voulus.
        extraOptions = [
          "--stop-timeout"
          "60"
        ];
        networks = [
          "mailserver"
        ];
        dependsOn = [
          "caddy"
        ];
      };
    };
}
