{ lib, ... }:

{
  networking = {
    hostName = "billcipher";

    # Serveur qui porte le MX de greep.fr : pas de bail à attendre au boot.
    # OVH livre l'IPv4 en DHCP sur un /32 avec une passerelle hors sous-réseau
    # (51.178.136.1), d'où la route /32 vers elle avant la route par défaut.
    useDHCP = lib.mkForce false;

    # Le module partagé active NetworkManager ; ici l'interface est déclarée en
    # dur, donc c'est le backend scripté qui la configure. Avec NM allumé,
    # networking.interfaces est ignoré et le nom du profil décide de tout.
    networkmanager.enable = lib.mkForce false;

    interfaces.ens3 = {
      ipv4.addresses = [
        {
          address = "51.178.140.107";
          prefixLength = 32;
        }
      ];
      ipv4.routes = [
        {
          address = "51.178.136.1";
          prefixLength = 32;
          options.scope = "link";
        }
      ];

      # IPv6 : ni DHCP ni SLAAC, OVH n'annonce pas de RA sur ce réseau (l'image
      # Debian met accept-ra: false). Adresse /128, /64 on-link, passerelle ::1.
      ipv6.addresses = [
        {
          address = "2001:41d0:305:2100::2e12";
          prefixLength = 128;
        }
      ];
      ipv6.routes = [
        {
          address = "2001:41d0:305:2100";
          prefixLength = 64;
        }
      ];
    };

    defaultGateway = lib.mkForce {
      address = "51.178.136.1";
      interface = "ens3";
    };
    defaultGateway6 = lib.mkForce {
      address = "2001:41d0:305:2100::1";
      interface = "ens3";
    };
  };

  # Le module partagé met l'utilisateur dans le groupe networkmanager, qui
  # n'existe plus quand NM est désactivé. On le déclare pour que l'activation
  # des comptes ne bute pas sur un groupe absent.
  users.groups.networkmanager = { };

  # Chez OVH l'interface s'appelle ens3 (netplan renommait enp0s3). On fixe le
  # nom par la MAC du port pour ne pas dépendre du schéma de nommage de udev.
  systemd.network.links."10-wan" = {
    matchConfig.MACAddress = "fa:16:3e:bf:61:47";
    linkConfig.Name = "ens3";
  };
}
