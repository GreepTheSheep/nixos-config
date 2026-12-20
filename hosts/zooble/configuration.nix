{ config, lib, ... }:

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
        amdgpu.enable = true;
      };

      system = {
        secureboot.enable = false;
        cloudmount.enable = true;

        bootloader.timeout = 2;

        nixos.garbageCollect = true;

        user.defaultuser = {
          pass = "$6$wpoCAeUVymh0/wJ8$.T2bnLYhQXc8ReqvbPVaH89g9cVeHuQVKHaBTCgTdH0xP6oAdMNWs7R5vkatJClJYbfG1u9EnXr8ELv2fPC.3/";
        };
      };

      userEnvironment = {
        enable = true;
        io.bluetooth.enable = true;

        # Jovian gère Steam, le Game Mode et gamescope : on ne charge pas le
        # bundle game (paquet Steam nixpkgs + session gamescope en double).
        game.steam.enable = false;
      };

      virtualisation.enable = false;
    };

    # ROCm/OpenCL : plusieurs Go inutiles sur un Deck (activé par
    # nixosModules/hardware/amdgpu.nix).
    hardware.amdgpu.opencl.enable = lib.mkForce false;

    # Règles udev du contrôleur intégré (utile dès la passe 1, sans Jovian).
    hardware.steam-hardware.enable = true;

    # Nécessaire pour déployer depuis jax :
    # nix copy --to ssh://greep@zooble ...
    nix.settings.trusted-users = [ config.nixos.system.user.defaultuser.name ];

    sops.age.keyFile = "/root/.secrets/keys.txt";
  };
}
