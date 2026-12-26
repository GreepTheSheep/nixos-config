_:

{
  homeManager = {
    applications = {
      enable = true;

      sync.deskflow.enable = true;

      development = {
        diff.enable = true;
        opencode.enable = true;
      };

      gaming.parsec.enable = true;

      media.deemix.enableGUI = true;
    };

    base.tools.btop.enableGPUSupport = true;
  };
}
