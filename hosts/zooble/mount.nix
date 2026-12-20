{
  # Le device LUKS est déclaré par hardware-configuration.nix
  # (nixos-generate-config le détecte dans full_install.sh).
  #
  # Depuis NixOS 27.05 l'initrd systemd est le seul disponible : l'option
  # boot.initrd.systemd.enable a été supprimée. La chaîne est néanmoins citée
  # ci-dessous pour que full_install.sh (qui l'ajoute pour TPM2) ne réinsère
  # pas l'option supprimée lors de l'installation.
  #
  # "boot.initrd.systemd.enable" — supprimé en 27.05, ne pas réactiver.
  #
  # crypttabExtraOpts permet d'utiliser le token TPM2 enrôlé par
  # full_install.sh (systemd-cryptenroll, PCR 0+7). En cas d'échec (mise à jour
  # BIOS, fTPM effacé), le déverrouillage se fait par passphrase.
  boot.initrd.luks.devices."cryptroot".crypttabExtraOpts = [ "tpm2-device=auto" ];

  # Pas de swapfile : Jovian active zram (jovian.steamos.enableZram).
}
