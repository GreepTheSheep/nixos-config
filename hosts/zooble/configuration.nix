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
      default = "unstable";
      description = "Nixpkgs channel to use for this host.";
    };
  };

  config = {
    host = {
      nixpkgs = "unstable";
      isLaptop = true;
    };

    nixos = {
      desktop = {
        enable = true;
        desktopEnvironment.plasma6 = {
          enable = true;
          essentialApps = false;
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
        amdgpu.enable = true;
      };

      system = {
        secureboot.enable = true;
        cloudmount.enable = true;

        nixos.garbageCollect = true;

        user.defaultuser = {
          pass = "$6$wpoCAeUVymh0/wJ8$.T2bnLYhQXc8ReqvbPVaH89g9cVeHuQVKHaBTCgTdH0xP6oAdMNWs7R5vkatJClJYbfG1u9EnXr8ELv2fPC.3/";
        };
      };

      userEnvironment = {
        enable = true;
        io.bluetooth.enable = true;

        game = {
          enable = true;
          steam = {
            enable = true;
            desktopAutostart = true;
            gamescopeSession = false;
            extest = false;
          };

          umu-launcher.enable = true;
        };
      };

      virtualisation.enable = false;
    };

    # Do not use OpenCL on deck
    hardware.amdgpu.opencl.enable = lib.mkForce false;

    sops.age.keyFile = "/root/.secrets/keys.txt";
  };
}
