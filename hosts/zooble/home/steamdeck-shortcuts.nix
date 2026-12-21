{ pkgs, ... }:

let
  switch-to-game-mode = pkgs.writeShellScript "switch-to-game-mode" ''
    systemctl --user start steamos-manager.service || true
    steamosctl set-default-login-mode game
    exec steamosctl switch-to-game-mode
  '';

  desktopFile = pkgs.writeTextFile {
    name = "switch-game-mode.desktop";
    executable = true;
    text = ''
      [Desktop Entry]
      Type=Application
      Name=Retour au mode Gaming
      Comment=Bascule vers l'interface Steam (gamescope)
      Exec=${switch-to-game-mode}
      Icon=steam
      Terminal=false
      StartupNotify=false
      Categories=Game;System;
      Keywords=steam;gamescope;
    '';
  };
in

{
  home.file = {
    ".local/share/applications/switch-game-mode.desktop".source = desktopFile;
    "Desktop/switch-game-mode.desktop".source = desktopFile;
  };
}
