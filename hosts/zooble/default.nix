{ lib, ... }:

{
  imports = [
    ./bootloader.nix
    ./configuration.nix
    ./hardware-configuration.nix
    ./jovian.nix
    ./mount.nix
    ./networking.nix
  ];
}
