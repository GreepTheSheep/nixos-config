{
  config,
  lib,
  pkgs,
  ...
}:

# ISO UEFI signée pour Secure Boot.
#
# Chaîne de démarrage :
#   firmware (clés Microsoft)
#     -> shim signé Microsoft (EFI/BOOT/BOOTX64.EFI)
#     -> GRUB signé avec la clé « installer » (EFI/BOOT/grubx64.efi)
#     -> UKI signée avec la clé « installer » (EFI/Linux/nixos.efi)
#
# GRUB est construit sans le module « linux » : il ne peut donc que
# chainloader des binaires EFI. La vérification de l'UKI passe par le protocole
# shim_lock (clé MOK), comme celle de GRUB. L'UKI est stockée sur le système de
# fichiers ISO9660 (pas dans l'image El Torito), pour rester sous la limite de
# taille de chargement El Torito.
#
# Les binaires sont signés après le build par sign-iso.sh : la clé privée ne
# doit jamais entrer dans le Nix store.
let
  uki = config.system.build.uki;
  ukiFile = config.system.boot.loader.ukiFile;

  # Shim signé Microsoft + MokManager signé Canonical (chargé par shim, pas
  # directement par le firmware).
  shimSigned = pkgs.fetchurl {
    urls = [
      "https://archive.ubuntu.com/ubuntu/pool/main/s/shim-signed/shim-signed_1.59+15.8-0ubuntu2_amd64.deb"
      "https://ftp.osuosl.org/pub/ubuntu/pool/main/s/shim-signed/shim-signed_1.59+15.8-0ubuntu2_amd64.deb"
      "https://mirrors.kernel.org/ubuntu/pool/main/s/shim-signed/shim-signed_1.59+15.8-0ubuntu2_amd64.deb"
    ];
    hash = "sha256-+O1xzi2RowS21euEmX+EbzMbVUV4vALb/njhOtisgak=";
  };

  shimPackage = pkgs.runCommand "shim-signed" { nativeBuildInputs = [ pkgs.dpkg ]; } ''
    mkdir -p $out
    dpkg-deb -x ${shimSigned} $out
  '';

  shimEfi = "${shimPackage}/usr/lib/shim/shimx64.efi.signed.latest";
  mmEfi = "${shimPackage}/usr/lib/shim/mmx64.efi";

  # GRUB minimal : pas de module « linux », uniquement chainloader.
  grubEfi =
    pkgs.runCommand "greep-live-mini-grubx64.efi"
      {
        nativeBuildInputs = [ pkgs.grub2_efi ];
      }
      ''
        mkdir -p $out
        grub-mkimage \
          --directory=${pkgs.grub2_efi}/lib/grub/${pkgs.grub2_efi.grubTarget} \
          --output=$out/grubx64.efi \
          --prefix=/EFI/BOOT \
          --format=${pkgs.grub2_efi.grubTarget} \
          fat iso9660 part_gpt part_msdos normal boot configfile chain halt reboot \
          efifwsetup search search_fs_file echo test
      '';

  grubCfg = pkgs.writeText "grub.cfg" ''
    set timeout=3
    set default=0

    menuentry "Greep NixOS Live Mini (Secure Boot)" {
      search --no-floppy --file --set=uki_root /EFI/Linux/nixos.efi
      if [ -z "$uki_root" ]; then
        echo "UKI introuvable : /EFI/Linux/nixos.efi"
        echo "Vérifiez que la clé USB a été écrite avec l'ISO signée."
        sleep 15
      else
        set root=$uki_root
        chainloader /EFI/Linux/nixos.efi
        boot
      fi
    }

    menuentry "Firmware setup" {
      fwsetup
    }

    menuentry "Reboot" {
      reboot
    }
  '';

  # Contenu de l'image El Torito : shim + MokManager + GRUB.
  efiBootTree = pkgs.runCommand "greep-live-mini-efi-boot" { } ''
    mkdir -p $out/EFI/BOOT

    cp ${shimEfi} $out/EFI/BOOT/BOOTX64.EFI
    cp ${shimEfi} $out/EFI/BOOT/shimx64.efi
    cp ${mmEfi} $out/EFI/BOOT/mmx64.efi
    cp ${grubEfi}/grubx64.efi $out/EFI/BOOT/grubx64.efi
    cp ${grubCfg} $out/EFI/BOOT/grub.cfg
    cp ${./installer.cer} $out/EFI/BOOT/installer.cer
  '';

  # Arbre EFI visible dans l'ISO : le contenu de l'image El Torito plus
  # l'UKI (trop grosse pour l'image El Torito elle-même).
  efiIsoTree = pkgs.runCommand "greep-live-mini-efi-iso" { } ''
    mkdir -p $out
    cp -r ${efiBootTree}/. $out/
    chmod -R u+w $out
    mkdir -p $out/EFI/Linux
    cp ${uki}/${ukiFile} $out/EFI/Linux/nixos.efi
  '';

  efiImg =
    pkgs.runCommand "greep-live-mini-efi.img"
      {
        nativeBuildInputs = with pkgs; [
          dosfstools
          mtools
          libfaketime
        ];
      }
      ''
        mkdir -p contents
        cp -r ${efiBootTree}/. contents/

        # Rendre l'image déterministe.
        find contents -exec touch --date=2000-01-01 {} +

        # Marge confortable pour la signature de GRUB, tout en restant sous la
        # limite El Torito de 32 Mio.
        usage_size=$(du -sb contents | cut -f1)
        image_size=$(( (usage_size * 13 / 10) + 8 * 1024 * 1024 ))
        image_size=$(( (image_size / 1048576 + 1) * 1048576 ))

        truncate -s "$image_size" "$out"
        mkfs.vfat --invariant -F 16 -i 12345678 -n EFIBOOT "$out"

        for d in $(find contents -mindepth 1 -type d | sort); do
          faketime "2000-01-01 00:00:00" mmd -i "$out" "::''${d#contents}"
        done

        for f in $(find contents -type f | sort); do
          mcopy -pvm -i "$out" "$f" "::''${f#contents}"
        done

        fsck.vfat -vn "$out"
      '';
in
{
  # ISO UEFI uniquement : on supprime le chemin BIOS/CSM, qui contournerait
  # Secure Boot.
  isoImage = {
    makeBiosBootable = lib.mkForce false;
    makeEfiBootable = lib.mkForce false;
    makeUsbBootable = lib.mkForce false;
    grubTheme = lib.mkForce null;
  };

  environment.systemPackages = with pkgs; [
    mokutil
  ];

  # Certificat public, utilisé pour retirer la clé MOK après installation.
  environment.etc."nixos-install/installer.cer".source = ./installer.cer;

  # On remplace l'ISO standard (GRUB non signé) par une ISO qui embarque
  # notre arbre EFI.
  system.build.isoImage = lib.mkForce (
    pkgs.callPackage "${pkgs.path}/nixos/lib/make-iso9660-image.nix" {
      inherit (config.isoImage) compressImage volumeID squashfsCompression;
      isoName = "${config.image.baseName}.iso";

      bootable = false;
      efiBootable = true;
      efiBootImage = "boot/efi.img";

      # MBR + GPT hybride pour que la clé USB soit reconnue par le firmware
      # (l'ISO reste UEFI-only : aucun chemin BIOS n'est amorçable).
      usbBootable = true;
      isohybridMbrImage = "${pkgs.syslinux}/share/syslinux/isohdpfx.bin";

      contents = config.isoImage.contents ++ [
        {
          source = "${efiIsoTree}/EFI";
          target = "/EFI";
        }
        {
          source = efiImg;
          target = "/boot/efi.img";
        }
      ];

      squashfsContents = config.isoImage.storeContents;
    }
  );
}
