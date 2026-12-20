_:

{
  networking.hostName = "zooble";

  nixos.system.networking = {
    enable = true;
    # Pas d'IP fixe : le Deck se connecte en Wi-Fi (DHCP).
  };
}
