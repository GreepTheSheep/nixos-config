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

      base = {
        caddy.enable = true;
        tools = {
          backrest.enable = true;
          cdemu.enable = true;
          scrutiny.enable = true;
        };
      };

      hardware = {
        amdcpu.enable = true;
        amdgpu.enable = true;
        nvidiagpu.enable = true;
        openrazer.enable = true;
        sc0710.enable = true; # Elgato 4K60 Pro MK.2
      };

      system = {
        secureboot.enable = true;
        boot.cachyos = true;
        nixosvm = {
          enable = true;
          memorySize = 24576;
        };
        cloudmount = {
          enable = true;
          useLocalAddress = true;
        };

        user.defaultuser = {
          pass = "$y$j9T$Gmd5se3DKJe4508IpvpNK.$Yq2XI4JqqbBrBIOSfjlWHYcKx.Po.ZEkqcKYm7LEtx/";
        };
      };

      userEnvironment = {
        enable = true;
        flatpak.enable = true;
        game = {
          enable = true;
          osu.enable = true;
          vr = {
            enable = true;
            enableWiVRn = true;
          };
        };
        io = {
          streamdeck.enable = true;
          bluetooth.enable = true;
          graphtablet.enable = true;
        };
        spotify.enable = true;
        wine.enable = true;
      };

      server = {
        cloudflared.enable = true;
        ollama = {
          enable = true;
          openFirewall = true;
          accel = "cuda";
        };
      };

      virtualisation = {
        enable = true;
        android.enable = true;
        docker.enable = true;
        vmware.enable = true;
        kvm.enable = true;
        waydroid.enable = true;
      };
    };

    sops.age.keyFile = "/root/.secrets/keys.txt";

    systemd.tpm2.enable = true;
  };
}
