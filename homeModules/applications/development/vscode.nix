{ config, lib, pkgs, ... }:

{
  options.homeManager = {
    applications.development.vscode = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        example = true;
        description = "Enable Visual Studio Code.";
      };
    };
  };

  config = lib.mkIf config.homeManager.applications.development.vscode.enable {
    programs.vscode = {
      enable = true;
      package = pkgs.vscode;
      mutableExtensionsDir = true;

      profiles.default = {
        extensions = with pkgs.vscode-extensions; [
          ms-ceintl.vscode-language-pack-fr
          shardulm94.trailing-spaces
          ms-vscode.test-adapter-converter
          hbenl.vscode-test-explorer
          vscode-icons-team.vscode-icons
          esbenp.prettier-vscode
          bbenoist.nix
          jnoortheen.nix-ide
          usernamehw.errorlens
          editorconfig.editorconfig
          ms-azuretools.vscode-docker
          ritwickdey.liveserver
          ms-vscode-remote.remote-containers
          #anthropic.claude-code
        ];

        keybindings = [
          {
            "key" = "ctrl+k ctrl+shift+b";
            "command" = "workbench.action.tasks.test";
          }
          {
            "key" = "ctrl+k ctrl+shift+t";
            "command" = "workbench.action.terminal.new";
          }
          {
            "key" = "ctrl+shift+t";
            "command" = "workbench.action.reopenClosedEditor";
          }
          {
            "key" = "ctrl+shift+n";
            "command" = "workbench.action.files.newUntitledFile";
          }
          {
            "key" = "ctrl+shift+w";
            "command" = "workbench.action.closeAllEditors";
          }
          {
            "key" = "ctrl+shift+s";
            "command" = "workbench.action.files.saveAll";
          }
        ];
      };
    };

    #home.file.".config/Code/User/settings.json".text = vsCodeSettings;
  };
}