{ lib, pkgs, ... }:

{
  options.host = {
    isLaptop = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Is the host a laptop ?";
    };

    isVM = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Is the host a VM ?";
    };

    isLiveIso = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Is the host a Live ISO ?";
    };

    nixpkgs = lib.mkOption {
      type = lib.types.enum [
        "stable"
        "unstable"
      ];
      default = "stable";
      description = "Nixpkgs channel to use for this host.";
    };
  };

  config = {
    host.nixpkgs = "stable";

    nixos = {
      desktop = {
        enable = true;
        desktopEnvironment = {
          plasma6.enable = true;
        };
        displayManager = {
          defaultSession = "plasma";
          sddm.enable = true;
        };
        windowManager = {
          hyprland.enable = false;
        };
      };

      hardware = {
        amdcpu.enable = true;
        nvidiagpu.enable = true;
      };

      userEnvironment = {
        enable = true;
        config.enable = lib.mkForce false;
        io.bluetooth.enable = true;
        kdeconnect.enable = lib.mkForce false;
        spotify.enable = lib.mkForce false;
      };

      system = {
        boot.kernel = pkgs.linuxPackages; # LTS Kernel

        user.defaultuser = {
          pass = "$6$wpoCAeUVymh0/wJ8$.T2bnLYhQXc8ReqvbPVaH89g9cVeHuQVKHaBTCgTdH0xP6oAdMNWs7R5vkatJClJYbfG1u9EnXr8ELv2fPC.3/";
        };
      };

      virtualisation = {
        enable = true;
        docker.enable = true;
      };
    };

    nixpkgs.hostPlatform = lib.mkForce "x86_64-linux";

    # Disable sops secrets for the live ISO (no SSH host keys available)
    sops = {
      age.sshKeyPaths = lib.mkForce [ ];
      secrets = lib.mkForce { };
      templates = lib.mkForce { };
    };

    hardware = {
      enableAllFirmware = true;
      enableAllHardware = true;
    };

    services = {
      spice-autorandr.enable = true;
      spice-vdagentd.enable = true;
      spice-webdavd.enable = true;
    };
  };
}
