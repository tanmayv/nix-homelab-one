{
  ...
}: {
  homelab.services = {
    enable = true;
    services = {
      "home-assistant.mundus.in" = {
        access = "lan+vpn";
        upstream = "http://10.27.0.2:8123";
        websockets = true;
      };

      "dashboard.mundus.in" = {
        access = "lan+vpn";
        upstream = "http://10.27.0.1:8088";
        websockets = false;
      };

      "nas.mundus.in" = {
        access = "lan+vpn";
        upstream = "http://10.27.0.10:8181";
        websockets = true;
      };

      "ha-status.mundus.in" = {
        access = "public";
        upstream = "http://127.0.0.1:8091";
        websockets = false;
      };

      "term.mundus.in" = {
        access = "lan+vpn";
        upstream = "http://127.0.0.1:7681";
        websockets = true;
      };

      "test.mundus.in" = {
        access = "public";
        upstream = "http://127.0.0.1:18080";
        websockets = false;
      };
    };
  };
}
