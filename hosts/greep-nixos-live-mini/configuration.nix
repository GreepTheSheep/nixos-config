{ lib, pkgs, ... }:

{
  options.host.nixpkgs = lib.mkOption {
    type = lib.types.enum [
      "stable"
      "unstable"
    ];
    default = "stable";
    description = "Nixpkgs channel to use for this host.";
  };

  config = {
    host.nixpkgs = "stable";

    networking.hostName = "greep-nixos-live-mini";

    # Utilisateur de l'ISO : autologin et sudo sans mot de passe via
    # profiles/installation-device.nix.
    users.users.greep = {
      isNormalUser = true;
      uid = 1000;
      extraGroups = [
        "wheel"
        "networkmanager"
        "video"
      ];
      initialHashedPassword = "";
      home = "/home/greep";
      createHome = true;
    };

    services.getty.autologinUser = lib.mkForce "greep";

    services.getty.helpLine = lib.mkForce ''
      NixOS live mini (Greep) — installation du Steam Deck

        sudo ./full_install.sh   (le script est dans ~greep)

      Réseau : nmtui
    '';

    # Script d'installation embarqué, copié dans ~greep au démarrage.
    environment.etc."nixos-install/full_install.sh" = {
      source = ../../full_install.sh;
      mode = "0755";
    };

    systemd.tmpfiles.rules = [
      "d /home/greep 0700 greep users -"
      "L+ /home/greep/full_install.sh - - - - /etc/nixos-install/full_install.sh"
    ];

    # Outils utilisés par le script (le profil installation-device fournit
    # déjà git, parted, cryptsetup, rsync, screen, nvme-cli, ...).
    environment.systemPackages = with pkgs; [
      btrfs-progs
      dosfstools
      util-linux
    ];

    # Installation pilotée par SSH possible.
    networking.firewall.allowedTCPPorts = [ 22 ];
    nix.settings.trusted-users = [ "greep" ];
  };
}
