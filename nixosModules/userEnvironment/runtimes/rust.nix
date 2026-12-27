{
  config,
  lib,
  pkgs,
  ...
}:

{
  options.nixos = {
    userEnvironment.runtimes.rust = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        example = true;
        description = "Enable Rust with rustup";
      };
    };
  };

  # Alternative: rust-overlay for a pinned stable.latest toolchain
  # 1) flake.nix:
  #   rust-overlay = {
  #     url = "github:oxalica/rust-overlay";
  #     inputs.nixpkgs.follows = "nixpkgs";
  #   };
  # 2) Apply the overlay in mkHost:
  #   nixpkgs.overlays = [ inputs.rust-overlay.overlays.default ];
  # 3) Replace rustc/cargo with:
  #   (pkgs.rust-bin.stable.latest.default)
  #   # exact version possible: rust-bin.stable."1.99.0".default
  #   # extensions: .override { extensions = [ "rustfmt" "clippy" ]; }

  config = lib.mkIf config.nixos.userEnvironment.runtimes.rust.enable {
    environment = {
      systemPackages = with pkgs; [
        rustc
        cargo
      ];

      sessionVariables.RUST_SRC_PATH = "${pkgs.rustPlatform.rustLibSrc}";
    };
  };
}
