{
  config,
  lib,
  pkgs,
  ...
}: let
  isDawnstar = config.networking.hostName == "dawnstar";
in {
  config = lib.mkMerge [
    {
      homelab.services.enable = true;

      homelab.home-assistant.publish = {
        enable = true;
        host = "home-assistant.mundus.in";
        access = "lan+vpn";
      };

      homelab.lan-dashboard.publish = {
        enable = true;
        host = "dashboard.mundus.in";
        access = "lan+vpn";
      };

      homelab.helloWorld.publish = {
        enable = true;
        host = "test.mundus.in";
        access = "public";
      };

      homelab.services.services = {
        "nas.mundus.in" = {
          access = "lan+vpn";
          upstream = "http://10.27.0.10:8181";
          websockets = true;
        };

        "term.mundus.in" = {
          access = "lan+vpn";
          upstream = "http://127.0.0.1:7681";
          websockets = true;
        };
      };

      homelab.services.apps = {
        "ha-status.mundus.in" = {
          access = "public";
          upstream = "http://127.0.0.1:8091";
          websockets = false;
        };
      };
    }

    (lib.mkIf isDawnstar {
      homelab.mqtt.enable = true;
      homelab.lan-dashboard.enable = true;
      homelab.helloWorld.enable = true;
      homelab.home-assistant = {
        enable = true;
        trustedProxies = [
          "127.0.0.1"
          "10.27.0.1"
        ];
      };

      services.ttyd = {
        enable = true;
        user = "tanmay";
        writeable = true;
        port = 7681;
        clientOptions.fontSize = "28";
        entrypoint = ["${pkgs.tmux}/bin/tmux" "new-session" "-A" "-s" "main"];
      };

      systemd.services.ttyd.serviceConfig = {
        Restart = "always";
        RestartSec = "5s";
      };

      environment.systemPackages = with pkgs; [];

      homelab.aiFirewall = {
        lanTcpPorts = [];
        lanUdpPorts = [];
        vpnTcpPorts = [];
        vpnUdpPorts = [];
      };
    })
  ];
}
