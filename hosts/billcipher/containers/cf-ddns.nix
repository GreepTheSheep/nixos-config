{
  config,
  lib,
  ...
}:

{
  options.host = {
    containers.cfddns = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Enable Cloudflare DDNS container for this host";
      };
    };
  };

  config =
    let
      subDomains = [
        "billcipher"
        "git"
        "pages"
        "grafana"
        "pb"
        "status"
        "bw"
        "wiki"
      ];
      ipv4subDomains = [
        "4.billcipher"
      ];
      ipv6subDomains = [
        "6.billcipher"
      ];

      domain = "greep.fr";
    in
    lib.mkIf config.host.containers.cfddns.enable {
      sops.secrets = {
        "docker/cfddns/api-token" = { };
      };

      sops.templates = {
        "cfddns-token.env".content = ''
          CLOUDFLARE_API_TOKEN=${config.sops.placeholder."docker/cfddns/api-token"}
        '';
      };

      virtualisation.oci-containers.containers."cloudflare-ddns" = {
        image = "timothyjmiller/cloudflare-ddns";
        environmentFiles = [
          config.sops.templates."cfddns-token.env".path
        ];
        environment = {
          TZ = "Europe/Paris";
          DOMAINS = lib.concatMapStringsSep "," (sub: "${sub}.${domain}") subDomains;
          IP4_DOMAINS = lib.concatMapStringsSep "," (sub: "${sub}.${domain}") ipv4subDomains;
          IP6_DOMAINS = lib.concatMapStringsSep "," (sub: "${sub}.${domain}") ipv6subDomains;
          PROXIED = "!is(billcipher.greep.fr) && !is(4.billcipher.greep.fr) && !is(6.billcipher.greep.fr) && !is(git.greep.fr)";
          #IP4_PROVIDER = "url:https://ipv4.getip.ovh/txt";
          #IP6_PROVIDER = "url:https://ipv6.getip.ovh/txt";
        };
        extraOptions = [
          "--security-opt=no-new-privileges:true"
          "--network=host"
        ];
      };
    };
}
