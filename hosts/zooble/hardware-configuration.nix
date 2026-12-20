# Placeholder : ce fichier est remplacé par celui généré par
# `nixos-generate-config` dans full_install.sh (le script l'écrit dans
# hosts/zooble/ avant nixos-install). Il ne sert qu'à permettre l'évaluation
# du flake avant l'installation.
{ lib, ... }:

{
  boot.initrd.availableKernelModules = [
    "nvme"
    "xhci_pci"
    "usbhid"
    "sd_mod"
  ];

  boot.kernelModules = [ "kvm-amd" ];

  fileSystems."/" = lib.mkDefault {
    device = "/dev/mapper/cryptroot";
    fsType = "btrfs";
    options = [ "subvol=@" ];
  };

  fileSystems."/home" = lib.mkDefault {
    device = "/dev/mapper/cryptroot";
    fsType = "btrfs";
    options = [ "subvol=@home" ];
  };

  fileSystems."/boot" = lib.mkDefault {
    device = "/dev/disk/by-label/ESP";
    fsType = "vfat";
    options = [
      "fmask=0022"
      "dmask=0022"
    ];
  };

  # Remplacé par l'UUID réel dans le fichier généré lors de l'installation.
  boot.initrd.luks.devices."cryptroot".device = lib.mkDefault "/dev/disk/by-label/nixos-crypt";
}
