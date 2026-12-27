{
  config,
  lib,
  pkgs,
  ...
}:

let
  spectacleOverlay = _self: super: {
    kdePackages = super.kdePackages // {
      spectacle = super.kdePackages.spectacle.overrideAttrs (oldAttrs: {
        nativeBuildInputs = oldAttrs.nativeBuildInputs or [ ] ++ [ super.makeWrapper ];
        postInstall = ''
          wrapProgram $out/bin/spectacle \
            --prefix PATH : ${
              super.tesseract5.override {
                enableLanguages = [
                  "eng"
                  "osd"
                  "fra"
                ];
              }
            }/bin \
            --set TESSDATA_PREFIX ${
              super.tesseract5.override {
                enableLanguages = [
                  "eng"
                  "osd"
                  "fra"
                ];
              }
            }/share/tessdata \
            --prefix LD_LIBRARY_PATH : ${
              super.tesseract5.override {
                enableLanguages = [
                  "eng"
                  "osd"
                  "fra"
                ];
              }
            }/lib
        '';
      });
    };
  };
in

{
  options.nixos = {
    desktop.desktopEnvironment.plasma6 = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        example = true;
        description = "Enable Plasma6 desktop environment.";
      };

      essentialApps = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Enable essantial KDE apps.";
      };

      merkuro = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Enable Merkuro apps (agenda, contacts and mails).";
      };
    };
  };

  config = lib.mkIf config.nixos.desktop.desktopEnvironment.plasma6.enable {
    nixpkgs.overlays = [ spectacleOverlay ];

    services.desktopManager.plasma6 = {
      enable = true;
      enableQt5Integration = true;
    };

    qt = {
      enable = true;
      platformTheme = "kde";
    };

    programs = {
      kdeconnect.package = lib.mkForce pkgs.kdePackages.kdeconnect-kde;

      kde-pim = {
        enable = true;
        merkuro = config.nixos.desktop.desktopEnvironment.plasma6.merkuro;
      };
    };

    environment = {
      # Plasma 6.8 SDDM theme and lock screen ask KWin to show the on-screen
      # keyboard, but KWin only exposes it when an input method is configured.
      etc."xdg/kwinrc".text = ''
        [Wayland]
        InputMethod=${pkgs.kdePackages.plasma-keyboard}/share/applications/org.kde.plasma.keyboard.desktop
      '';

      plasma6.excludePackages =
        with pkgs;
        with kdePackages;
        [
          elisa
          breeze
          breeze-icons
          breeze-gtk
          oxygen
          oxygen-icons
          oxygen-sounds
          plasma-workspace-wallpapers
          plasma-welcome
          kmahjongg
          kmail
          kmines
          konversation
          korganizer
          kpat
          ksudoku
          ktorrent
          ktnef
        ]
        ++ lib.optionals (!config.nixos.desktop.desktopEnvironment.plasma6.essentialApps) (
          with pkgs;
          with kdePackages;
          [
            skanpage
            okular
          ]
        );

      systemPackages =
        with pkgs;
        with kdePackages;
        [
          kaccounts-providers
          kaccounts-integration
          plasma-browser-integration
          plasma-pa
          plasma-nm
          plasma-disks
          plasma5support
          plasma-desktop
          plasma-thunderbolt
          plasma-integration
          plasma-systemmonitor
          plasma-activities-stats
          plasma-wayland-protocols
          print-manager
          libplasma
          libkgapi
          systemsettings
          powerdevil
          kpipewire
          konsole
          bluedevil
          kdeplasma-addons
          kaccounts-integration
          filelight
          maliit-keyboard
          libksysguard
          kate
          colord-kde
          spectacle
          libkdepim
          kdepim-runtime
          kdepim-addons
          kcalc
          kcharselect
          kcolorchooser
          ksystemlog
          kwallet-pam
          sddm-kcm
          wallpaper-engine-plugin
        ];
    };
  };
}
