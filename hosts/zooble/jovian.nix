{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:

{
  imports = [
    inputs.jovian.nixosModules.default
  ];

  jovian = {
    devices.steamdeck = {
      enable = true;
      autoUpdate = true;
    };

    hardware = {
      has.amd.gpu = true;
      valve.enable = true;
    };

    steam = {
      enable = true;
      autoStart = true;
      user = config.nixos.system.user.defaultuser.name;
      desktopSession = "plasma";
    };

    decky-loader = {
      enable = true;
      user = config.nixos.system.user.defaultuser.name;
    };
  };

  # Create Steam CEF debugging file if it doesn't exist for Decky Loader.
  systemd.services.steam-cef-debug = lib.mkIf config.jovian.decky-loader.enable {
    description = "Create Steam CEF debugging file";
    serviceConfig = {
      Type = "oneshot";
      User = config.nixos.system.user.defaultuser.name;
      ExecStart = "/bin/sh -c 'mkdir -p ~/.steam/steam && [ ! -f ~/.steam/steam/.cef-enable-remote-debugging ] && touch ~/.steam/steam/.cef-enable-remote-debugging || true'";
    };
    wantedBy = [ "multi-user.target" ];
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
