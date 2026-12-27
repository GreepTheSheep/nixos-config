{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.nixos = {
    base.tools.common = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        example = true;
        description = "Enable common tools.";
      };
    };
  };

  config = lib.mkIf config.nixos.base.tools.common.enable {
    environment = {
      systemPackages =
        with pkgs;
        [
          # fetchers
          fastfetch
          cpufetch
          hwinfo

          # terminal file manager
          ranger

          # archives
          cdrkit
          p7zip
          unrar
          unzip
          xz
          zip
          zstd

          # utils
          coreutils
          toybox
          parted
          screen
          wget
          curl
          ncdu
          jq
          usbutils
          flac
          aha
          kbd
          jp2a
          nss
          nss.tools

          # networking tools
          inetutils
          ipfetch
          iftop
          nmap
          ipcalc
          wakeonlan
          wireguard-tools

          # system call monitoring
          progress
          lsof # list open files
          ltrace # library call monitoring
          strace # system call monitoring

          # nix parsers, utilities and docs
          nixfmt
          nil
          nixd
          nixdoc
          direnv
          niv

          # development tools
          gcc
          pkg-config

          ntfsprogs # ntfs3g
          ntfsprogs-plus # NTFS file system utilities
          exfatprogs # exFAT file system utilities
          e2fsprogs # ext file system utilities
          btrfs-progs # btrfs file system utilities
        ]
        ++ lib.optionals config.nixos.desktop.enable [
          # GUI tools
          gparted
        ];

      sessionVariables.PKG_CONFIG_PATH = "${pkgs.openssl.dev}/lib/pkgconfig";
    };
  };
}
