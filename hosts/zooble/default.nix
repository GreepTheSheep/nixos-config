{ lib, ... }:

{
  imports = [
    ./bootloader.nix
    ./configuration.nix
    ./mount.nix
    ./networking.nix

    # Passe 2 : décommenter une fois le Deck installé et joignable en SSH.
    # Jovian est importé ici (et pas dans configuration.nix) car mkHost
    # pré-évalue configuration.nix avec le lib de nixpkgs stable, ce qui ferait
    # échouer l'assertion "Jovian requiert NixOS >= 27.05".
    # ./jovian.nix
  ]
  # hardware-configuration.nix est généré par full_install.sh sur la machine.
  ++ lib.optionals (builtins.pathExists ./hardware-configuration.nix) [
    ./hardware-configuration.nix
  ];
}
