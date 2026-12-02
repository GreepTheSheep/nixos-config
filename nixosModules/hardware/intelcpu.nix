{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.nixos = {
    hardware.intelcpu = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        example = true;
        description = "Enable Intel CPU support.";
      };
    };
  };

  config = lib.mkIf config.nixos.hardware.intelcpu.enable {
    boot = {
      kernelParams = [
        "intel_iommu=on"
        "iommu=pt"
      ];
      kernelModules = [ "kvm-intel" ];
      initrd.availableKernelModules = [ "snd-hda-intel" ];
    };

    hardware = {
      enableAllFirmware = true; # unfree firmware drivers
      enableRedistributableFirmware = true;
      cpu.intel.updateMicrocode = true;
    };

    environment.systemPackages = with pkgs; [
      microcode-intel
    ];
  };
}
