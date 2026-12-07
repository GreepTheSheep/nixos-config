_:

{
  imports = [
    #./containers

    ./configuration.nix
    ./hardware-configuration.nix
    ./networking.nix
    ./bootloader.nix
  ];
}