{
  lib,
  pkgs,
  ...
}: {
  imports = [../deployd-vm];

  # Disposable manual-demo account only. Do not copy these settings into
  # production hosts or any remotely exposed environment.
  users.users.demo = {
    isNormalUser = true;
    initialPassword = "demo";
  };

  services.xserver.enable = true;
  services.xserver.displayManager.lightdm.enable = true;
  services.xserver.desktopManager.xfce.enable = true;
  services.displayManager.defaultSession = "xfce";
  services.displayManager.autoLogin = {
    enable = true;
    user = "demo";
  };

  programs.firefox.enable = true;

  environment.etc."xdg/autostart/deployd-vm-services.desktop".text = ''
    [Desktop Entry]
    Type=Application
    Version=1.0
    Name=Deployd VM Services
    Comment=Open the deployd VM demo services in Firefox
    Exec=${pkgs.bash}/bin/bash -lc 'sleep 3; exec ${pkgs.firefox}/bin/firefox --new-window http://127.0.0.1:9080/ http://127.0.0.1/'
    Terminal=false
    X-GNOME-Autostart-enabled=true
  '';

  virtualisation.vmVariant = {
    virtualisation = {
      memorySize = lib.mkForce 4096;
      graphics = lib.mkForce true;
      forwardPorts = lib.mkForce [
        {
          from = "host";
          host.port = 2222;
          guest.port = 22;
        }
        {
          from = "host";
          host.port = 8080;
          guest.port = 80;
        }
      ];
    };
  };
}
