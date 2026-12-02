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
    sops.age.keyFile = "/root/.secrets/keys.txt";

    host.containers.enable = true;

    nixos = {
      desktop.enable = false;
      userEnvironment.enable = false;
      hardware = {
        amdcpu.enable = true;
      };
      system.user.defaultuser = {
        pass = "$6$wpoCAeUVymh0/wJ8$.T2bnLYhQXc8ReqvbPVaH89g9cVeHuQVKHaBTCgTdH0xP6oAdMNWs7R5vkatJClJYbfG1u9EnXr8ELv2fPC.3/";
      };
      virtualisation = {
        enable = true;
        docker.enable = true;
      };
      system.motd = {
        enable = true;
        content = builtins.readFile ./motd;
      };
    };
  };
}
