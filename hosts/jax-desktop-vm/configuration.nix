{ lib, ... }:

{
  options.host = {
    isLaptop = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Is the host a laptop ?";
    };

    isVM = lib.mkOption {
      type = lib.types.bool;
      default = true;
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

    virtualisation.vmware.guest.enable = true;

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
        #sc0710.enable = true; # Elgato 4K60 Pro MK.2
      };
      server = {
        ollama = {
          enable = true;
          openFirewall = true;
        };
      };

      system.user.defaultuser = {
        pass = "$6$wpoCAeUVymh0/wJ8$.T2bnLYhQXc8ReqvbPVaH89g9cVeHuQVKHaBTCgTdH0xP6oAdMNWs7R5vkatJClJYbfG1u9EnXr8ELv2fPC.3/";
      };
      userEnvironment = {
        enable = true;
        flatpak.enable = true;
      };
    };
  };
}
