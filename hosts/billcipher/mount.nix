_:

{
  fileSystems =
    let
      btrfsPartDevice = "/dev/disk/by-uuid/945bb64e-c029-472b-a18f-2873e5bae176";
      bootPartDevice = "/dev/disk/by-uuid/1221-0B5B";
    in
    {
      "/" = {
        device = btrfsPartDevice;
        fsType = "btrfs";
        options = [ "subvol=@" ];
      };

      "/home" = {
        device = btrfsPartDevice;
        fsType = "btrfs";
        options = [ "subvol=@home" ];
      };

      "/nix" = {
        device = btrfsPartDevice;
        fsType = "btrfs";
        options = [ "subvol=@nix" ];
      };

      "/var/lib/docker" = {
        device = btrfsPartDevice;
        fsType = "btrfs";
        options = [ "subvol=@docker" ];
      };

      "/var/log" = {
        device = btrfsPartDevice;
        fsType = "btrfs";
        options = [ "subvol=@log" ];
      };

      "/boot" = {
        device = bootPartDevice;
        fsType = "vfat";
        options = [
          "fmask=0022"
          "dmask=0022"
        ];
      };
    };

  swapDevices = [
    {
      device = "/swapfile";
      size = 32768;
      priority = 10;
    }
  ];
}
