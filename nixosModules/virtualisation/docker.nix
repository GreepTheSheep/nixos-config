{
  config,
  lib,
  pkgs,
  ...
}:

{
  options = {
    nixos.virtualisation.docker = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        example = true;
        description = "Enable Docker virtualisation.";
      };
    };
  };

  config = lib.mkIf config.nixos.virtualisation.docker.enable {
    virtualisation = {
      docker = {
        enable = true;
        enableOnBoot = true;
        extraPackages = with pkgs; [
          lazydocker
          oxker
        ];
        daemon.settings = {
          registry-mirrors = [ "https://mirror.gcr.io" ];
          features.cdi = true;
        };
      };
      oci-containers.backend = "docker";

      # Suppress the nvidia-container-toolkit driver assertion in VM builds,
      # since the nvidia driver is not available in the VM variant.
      vmVariant = {
        hardware.nvidia-container-toolkit.suppressNvidiaDriverAssertion = true;
      };
    };

    hardware.nvidia-container-toolkit.enable = config.nixos.hardware.nvidiagpu.enable;

    users.users."${config.nixos.system.user.defaultuser.name}" = {
      extraGroups = [
        "docker"
      ];
    };

    environment.systemPackages = with pkgs; [
      lazydocker
      oxker
    ];
  };
}
