{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.homelab.core.fixtures.helloWorld;
  siteDir = pkgs.writeTextDir "index.html" cfg.html;
in {
  options.homelab.helloWorld = {
    enable = lib.mkEnableOption "Hello world web page (for end-to-end ingress testing)";

    bindAddress = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1";
      description = "Address to bind the local HTTP server to.";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 18080;
      description = "Local HTTP port to serve on.";
    };

    html = lib.mkOption {
      type = lib.types.lines;
      default = ''
        <!doctype html>
        <html lang="en">
          <head>
            <meta charset="utf-8" />
            <meta name="viewport" content="width=device-width, initial-scale=1" />
            <title>hello world</title>
            <style>
              body { font-family: system-ui, Segoe UI, Roboto, Helvetica, Arial, sans-serif; margin: 32px; }
              .card { max-width: 720px; padding: 20px; border: 1px solid #ddd; border-radius: 12px; }
              code { background: #f2f2f2; padding: 2px 6px; border-radius: 6px; }
            </style>
          </head>
          <body>
            <div class="card">
              <h1>Hello world</h1>
              <p>If you can read this, public ingress is working.</p>
              <p class="muted">Served by <code>homelab.helloWorld</code>.</p>
            </div>
          </body>
        </html>
      '';
      description = "HTML content to serve at `/`.";
    };

    publish = {
      enable = lib.mkEnableOption "publish the hello-world test page through homelab.services";

      host = lib.mkOption {
        type = lib.types.str;
        default = "test.${config.homelab.core.network.router.domain}";
        description = "Hostname to register in homelab.services.";
      };

      access = lib.mkOption {
        type = lib.types.enum ["lan" "lan+vpn" "public"];
        default = "public";
        description = "Access policy for the published hello-world service.";
      };
    };
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.publish.enable {
      homelab.services.enable = lib.mkDefault true;
      homelab.services.apps.${cfg.publish.host} = {
        access = cfg.publish.access;
        upstream = "http://${cfg.bindAddress}:${toString cfg.port}";
        websockets = false;
      };
    })

    (lib.mkIf cfg.enable {
      services.nginx.enable = true;
      services.nginx.virtualHosts."homelab-hello-world-local" = {
        listen = [
          {
            addr = cfg.bindAddress;
            port = cfg.port;
          }
        ];
        locations."/" = {
          root = siteDir;
          extraConfig = ''
            try_files $uri $uri/ /index.html =404;
          '';
        };
        extraConfig = ''
          access_log off;
        '';
      };
    })
  ];
}
