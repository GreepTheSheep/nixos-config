{ config, inputs, lib, pkgs, ... }:

{
  imports = [
    inputs.jovian.nixosModules.default

    # EmuDeck (désactivé par défaut) : décommenter pour activer flatpak et les
    # dépendances de l'AppImage EmuDeck. Voir hosts/zooble/README.md.
    # ./emudeck.nix
  ];

  jovian = {
    devices.steamdeck.enable = true;

    steam = {
      enable = true;
      autoStart = true;
      user = config.nixos.system.user.defaultuser.name;

      # « Switch to Desktop » lance Plasma 6.
      desktopSession = "plasma";
    };

    decky-loader.enable = true;
  };

  # nixosModules/system/boot.nix assigne boot.kernelPackages depuis cette
  # option, ce qui écrase le mkDefault de Jovian : on reprend le noyau Valve
  # (fan control, DSP, vpower) explicitement.
  nixos.system.boot = {
    cachyos = lib.mkForce false;
    kernel = pkgs.jovianPackages.linuxPackages;
  };

  # jovian.steam.autoStart assigne services.displayManager.defaultSession ;
  # on force la même valeur que la définition de nixosModules/desktop/.../sddm.nix
  # pour éviter un conflit de définitions.
  nixos.desktop.displayManager.defaultSession = lib.mkForce "gamescope-wayland";

  # Jovian attend "Ignore" (vpower gère la batterie critique), incompatible
  # avec le "HybridSleep" de nixosModules/system/powermanagement.nix.
  services.upower.criticalPowerAction = lib.mkForce "Ignore";

  # steamos-manager gère déjà les profils de performance / TDP.
  services.power-profiles-daemon.enable = lib.mkForce false;
}
