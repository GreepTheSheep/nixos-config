{ config, lib, pkgs, ... }:

# Adapted for the new SANE module of nixpkgs >= 2026-11 (unstable), which
# removed `hardware.sane.configDir`, `hardware.sane.snapshot` and
# `pkgs.mkSaneConfig`. libsane now reads its configuration from
# `/etc/sane.d`, so extra lines are merged into a per-backend `<backend>.conf`
# placed there (files in `/etc/sane.d` take precedence over the store ones).

with lib;

let

  cfg = config.hardware.sane;

  pkg = cfg.backends-package.override {
    scanSnapDriversUnfree = cfg.drivers.scanSnap.enable;
    scanSnapDriversPackage = cfg.drivers.scanSnap.package;
  };

  backends = [ pkg ] ++ cfg.extraBackends;

  configDirs = map (backend: "${backend}/etc/sane.d") backends;

  # Copy the upstream `<name>.conf` (if a backend ships one) and append the
  # extra lines to it.
  mergeConfig =
    name: extra:
    pkgs.runCommand "sane-${name}.conf" { } ''
      for dir in ${escapeShellArgs configDirs}; do
        if [ -f "$dir/${name}.conf" ]; then
          cat "$dir/${name}.conf" > $out
          break
        fi
      done
      touch $out
      printf '%s\n' ${escapeShellArg extra} >> $out
    '';

in

{
  options = {
    hardware.sane.extraConfig = mkOption {
      type = types.attrsOf types.lines;
      default = { };
      example = {
        "some-backend" = "# some lines to add to its .conf";
      };
      description = ''
        Lines to append to the configuration file of the given SANE backend.
        The attribute name is the backend name (e.g. `genesys`) and the value
        is written to `/etc/sane.d/<backend>.conf`.
      '';
    };
  };

  config = mkIf (cfg.enable && cfg.extraConfig != { }) {
    environment.etc = mapAttrs' (
      name: extra:
      nameValuePair "sane.d/${name}.conf" {
        source = mergeConfig name extra;
      }
    ) cfg.extraConfig;
  };
}
