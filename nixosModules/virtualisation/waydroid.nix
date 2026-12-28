{ config, lib, pkgs, ... }:

{
  options.nixos = {
    virtualisation.waydroid = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        example = true;
        description = "Enable waydroid virtualisation.";
      };
    };
  };

  config = lib.mkIf config.nixos.virtualisation.waydroid.enable {
    virtualisation.waydroid = {
      enable = true;

      # Le dnsmasq interne de Waydroid lit tout /etc/hosts ; avec les blocklists
      # (plusieurs millions d'entrées) cela retarde le DHCP de plusieurs minutes.
      package = pkgs.waydroid-nftables.overrideAttrs (old: {
        postPatch = (old.postPatch or "") + ''
          substituteInPlace data/scripts/waydroid-net.sh \
            --replace-fail 'dnsmasq $LXC_DHCP_CONFILE_ARG' 'dnsmasq --no-hosts $LXC_DHCP_CONFILE_ARG'
        '';
      });
    };

    users.users."${config.nixos.system.user.defaultuser.name}" = {
      extraGroups = [
        "render"
        "video"
      ];
    };
  };
}