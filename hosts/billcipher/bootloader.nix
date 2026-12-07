{ lib, ... }: {
  # Le VPS OVH de billcipher démarre en BIOS (SeaBIOS) : /sys/firmware/efi est
  # absent sur le Debian d'origine, et OVH n'expose aucun réglage UEFI sur un VPS.
  # nixosModules/system/bootloader.nix installe Limine en EFI uniquement
  # (efiSupport = true), ce qui donne un disque non amorçable ici. On repasse
  # Limine en BIOS sur la partition EF02 de 2M déclarée dans ./disko.nix.
  boot.loader.limine = {
    efiSupport = lib.mkForce false;
    biosSupport = lib.mkForce true;
    biosDevice = lib.mkForce "/dev/sda";
    partitionIndex = lib.mkForce 1;
  };

  # Secure Boot n'existe pas en mode BIOS.
  nixos.system.secureboot.enable = lib.mkForce false;
}
