{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:

{
  options.nixos = {
    system.boot = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        example = true;
        description = "Set boot options.";
      };

      cachyos = lib.mkOption {
        type = lib.types.bool;
        default = false;
        example = true;
        description = "Use a CachyOS kernel (enables the nix-cachyos-kernel overlay).";
      };

      kernel = lib.mkOption {
        type = lib.types.raw;
        default =
          if config.nixos.system.boot.cachyos then
            pkgs.cachyosKernels.linuxPackages-cachyos-latest
          else
            pkgs.linuxPackages_latest;
        example = pkgs.linuxPackages_zen;
        description = "Set the default kernel package.";
      };
    };
  };

  config = lib.mkIf config.nixos.system.boot.enable {
    nix.settings = lib.mkIf config.nixos.system.boot.cachyos {
      substituters = [
        "https://cache.lantian.pub/lantian"
        "https://cache.xinux.uz"
      ];
      trusted-public-keys = [
        "lantian:WVGO7vsRMSEN+h7Lp7kv6SAmrkEXgUGbbXm7jMDjBuQ="
        "cache.xinux.uz:BXCrtqejFjWzWEB9YuGB7X2MV4ttBur1N8BkwQRdH+0="
      ];
    };

    nixpkgs.overlays = lib.mkIf config.nixos.system.boot.cachyos [
      inputs.nix-cachyos-kernel.overlays.pinned
    ];

    boot = {
      kernelPackages = config.nixos.system.boot.kernel;
      plymouth.enable = lib.mkIf config.nixos.desktop.enable true;

      initrd = {
        availableKernelModules = [ "sr_mod" ];
        kernelModules = [ "dm-snapshot" ];

        systemd = {
          storePaths = [ pkgs.kbd ];
          services.numlock = {
            description = "Enable NumLock on TTYs";
            wantedBy = [ "initrd.target" ];
            after = [ "systemd-vconsole-setup.service" ];
            serviceConfig = {
              Type = "oneshot";
            };
            script = ''
              for tty in /dev/tty{1..6}; do
                ${pkgs.kbd}/bin/setleds -D +num < $tty
              done
            '';
          };
        };
      };

      kernelModules = [
        "fuse"
      ];

      kernelParams = [
        "loglevel=3"
        "udev.log-priority=3"
        "vt.global_cursor_default=1"
      ]
      ++ lib.optionals config.nixos.desktop.enable [
        "quiet"
        "splash"
      ];

      supportedFilesystems = [
        "ntfs"
        "ntfs-3g"
      ];
    };

    environment.systemPackages = [ pkgs.ntfs3g ];

    services = {
      fwupd.enable = true;
      acpid.enable = true;
      udisks2.enable = true; # power managment events
    };

    security.polkit.enable = true; # login for actions without root
  };
}
