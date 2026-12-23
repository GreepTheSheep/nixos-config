{ lib, ... }:

{
  options.host = {
    isLaptop = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Is the host a laptop ?";
    };

    isVM = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Is the host a VM ?";
    };

    isLiveIso = lib.mkOption {
      type = lib.types.bool;
      default = false;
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
        intelcpu.enable = true;
        intelgpu.enable = true;
      };

      system = {
        secureboot.enable = true;
        boot.cachyos = true;
        cloudmount.enable = true;

        user.defaultuser = {
          pass = "$6$wpoCAeUVymh0/wJ8$.T2bnLYhQXc8ReqvbPVaH89g9cVeHuQVKHaBTCgTdH0xP6oAdMNWs7R5vkatJClJYbfG1u9EnXr8ELv2fPC.3/";
        };
      };

      userEnvironment = {
        enable = true;
        io.bluetooth.enable = true;

        game.steam.enable = true;
      };

      virtualisation = {
        enable = true;
        android.enable = true;
        docker.enable = true;
        vmware.enable = true;
        waydroid.enable = true;
      };
    };

    sops.age.keyFile = "/root/.secrets/keys.txt";
  };
}
