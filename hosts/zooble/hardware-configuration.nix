{
  config,
  lib,
  modulesPath,
  ...
}:

{
  imports = [
    (modulesPath + "/installer/scan/not-detected.nix")
  ];

  boot = {
    initrd = {
      kernelModules = [ ];
      availableKernelModules = [
        "nvme"
        "xhci_pci"
        "usbhid"
        "sdhci_pci"
      ];
      luks.devices."cryptroot" = {
        device = "/dev/disk/by-uuid/e8bd55a8-6d2d-4437-8f00-31be83e41c24";
        crypttabExtraOpts = [ "tpm2-device=auto" ];
      };
    };
    kernelModules = [ "kvm-amd" ];
    kernelParams = [ "acpi_backlight=video" ];
    extraModulePackages = [ ];
  };

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
  hardware.cpu.amd.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;
}
