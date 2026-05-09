{
  config,
  lib,
  pkgs,
  ...
}: let
  isDawnstar = config.networking.hostName == "dawnstar";
  wellnessCompass = pkgs.buildNpmPackage {
    pname = "my-wellness-compass";
    version = "local";
    src = ../source-code/my-wellness-compass;
    npmDepsHash = "sha256-bdL+PBibRLeA+Kp8oS0In1H6xKQjZjlJJRn/U08FUaE=";
    npmBuildScript = "build";
    npmDepsFetcherVersion = 2;
    npmFlags = ["--legacy-peer-deps"];
    makeCacheWritable = true;
    nativeBuildInputs = [pkgs.makeWrapper];
    installPhase = ''
      runHook preInstall
      mkdir -p $out/lib/my-wellness-compass $out/bin
      cp -r dist server node_modules package.json package-lock.json $out/lib/my-wellness-compass/
      makeWrapper ${pkgs.nodejs}/bin/node $out/bin/wellness-api \
        --add-flags $out/lib/my-wellness-compass/node_modules/tsx/dist/cli.mjs \
        --add-flags $out/lib/my-wellness-compass/server/index.ts \
        --chdir $out/lib/my-wellness-compass
      runHook postInstall
    '';
  };
  wellnessCaddyfile = pkgs.writeText "wellness-caddyfile" ''
    :8081 {
      root * ${wellnessCompass}/lib/my-wellness-compass/dist
      encode zstd gzip

      route {
        @api path /api/*
        reverse_proxy @api 127.0.0.1:3001

        try_files {path} /index.html
        file_server
      }
    }
  '';
  piRemoteWebUi = pkgs.buildNpmPackage {
    pname = "pi-remote-web-ui";
    version = "94d20cdc";
    src = pkgs.fetchFromGitHub {
      owner = "VVander";
      repo = "pi-remote-web-ui";
      rev = "94d20cdcf321e952d84fc700c7be4f6fcd6e965f";
      hash = "sha256-VzmSCCY6+ynvsr3QCDuTxBn96OfQhT73hCUvJ1sEz8c=";
    };
    npmDepsHash = "sha256-uDh+VqahdwaULi+yzzn0qVEtRSEibp0+sKExeLnnvIg=";
    npmBuildScript = "build:all";
    nativeBuildInputs = [pkgs.makeWrapper];
    installPhase = ''
      runHook preInstall
      mkdir -p $out/lib/pi-remote-web-ui $out/bin
      cp -r dist dist-server node_modules package.json $out/lib/pi-remote-web-ui/
      makeWrapper ${pkgs.nodejs}/bin/node $out/bin/pi-remote-web-ui \
        --add-flags $out/lib/pi-remote-web-ui/dist-server/index.js \
        --chdir $out/lib/pi-remote-web-ui
      runHook postInstall
    '';
  };
  forgejoAdminBootstrap = pkgs.writeShellScript "forgejo-admin-bootstrap" ''
    set -euo pipefail

    export FORGEJO_WORK_DIR=/var/lib/forgejo
    admin_user="tanmay"

    if ${pkgs.su}/bin/su -s ${pkgs.bash}/bin/bash forgejo -c \
      '${config.services.forgejo.package}/bin/forgejo admin user list --admin --config /var/lib/forgejo/custom/conf/app.ini | ${pkgs.gnugrep}/bin/grep -Eq "(^|[[:space:]])'"$admin_user"'([[:space:]]|$)"'; then
      exit 0
    fi

    password="$(${pkgs.coreutils}/bin/cat /run/secrets/forgejo-initial-admin-password)"

    exec ${pkgs.su}/bin/su -s ${pkgs.bash}/bin/bash forgejo -c \
      '${config.services.forgejo.package}/bin/forgejo admin user create \
        --config /var/lib/forgejo/custom/conf/app.ini \
        --username tanmay \
        --email 12tanmayvijay@gmail.com \
        --password '"'"'$password'"'"' \
        --admin \
        --must-change-password=false'
  '';
  beetsConfig = pkgs.writeText "beets-config.yaml" ''
    directory: /mnt/nas/media/Music
    library: /home/tanmay/.local/share/beets/library.db

    import:
      move: no
      copy: no
      write: yes
      incremental: yes
      timid: no

    plugins:
      - chroma
      - fetchart
      - embedart
      - scrub
      - mbsync

    chroma:
      auto: yes

    fetchart:
      auto: yes
      sources:
        - coverart
        - itunes
        - amazon
        - albumart

    embedart:
      auto: yes
      compare_threshold: 10

    scrub:
      auto: no
  '';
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

        "git.mundus.in" = {
          access = "lan";
          upstream = "http://127.0.0.1:3000";
          websockets = false;
        };

        "nzbget.mundus.in" = {
          access = "lan";
          upstream = "http://127.0.0.1:6789";
          websockets = false;
        };

        "radarr.mundus.in" = {
          access = "lan";
          upstream = "http://127.0.0.1:7878";
          websockets = false;
        };

        "lidarr.mundus.in" = {
          access = "lan";
          upstream = "http://127.0.0.1:8686";
          websockets = false;
        };

        "prowlarr.mundus.in" = {
          access = "lan";
          upstream = "http://127.0.0.1:9696";
          websockets = false;
        };

        "music.mundus.in" = {
          access = "lan";
          upstream = "http://127.0.0.1:8095";
          websockets = true;
        };
      };

      homelab.services.apps = {
        "ha-status.mundus.in" = {
          access = "public";
          upstream = "http://127.0.0.1:8091";
          websockets = false;
        };

        "pi.mundus.in" = {
          access = "lan+vpn";
          upstream = "http://127.0.0.1:8080";
          websockets = true;
        };

        "wellness.mundus.in" = {
          access = "lan+vpn";
          upstream = "http://127.0.0.1:8081";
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

      services.forgejo = {
        enable = true;
        database.type = "postgres";
        settings = {
          server = {
            DOMAIN = "git.mundus.in";
            ROOT_URL = "https://git.mundus.in/";
            HTTP_ADDR = "127.0.0.1";
          };
          service.DISABLE_REGISTRATION = true;
          session.COOKIE_SECURE = true;
        };
      };

      services.nzbget = {
        enable = true;
        user = "nzbget";
        group = "media_users";
        settings = {
          ControlIP = "127.0.0.1";
          ControlPort = 6789;
          MainDir = "/var/lib/nzbget";
          DestDir = "/var/lib/nzbget/downloads/completed";
          InterDir = "/var/lib/nzbget/downloads/incoming";
          NzbDir = "/var/lib/nzbget/nzb";
          ScriptDir = "/var/lib/nzbget/scripts";
        };
      };

      services.radarr = {
        enable = true;
        user = "radarr";
        group = "media_users";
        settings = {
          server = {
            bindaddress = "127.0.0.1";
            port = 7878;
          };
        };
      };

      services.lidarr = {
        enable = true;
        user = "lidarr";
        group = "media_users";
        settings = {
          server = {
            bindaddress = "127.0.0.1";
            port = 8686;
          };
        };
      };

      services.prowlarr = {
        enable = true;
        settings = {
          server = {
            bindaddress = "127.0.0.1";
            port = 9696;
          };
        };
      };

      services.music-assistant = {
        enable = true;
        openFirewall = true;
        providers = [
          "airplay"
          "builtin"
          "dlna"
          "filesystem_local"
          "hass"
          "hass_players"
          "heos"
          "radiobrowser"
          "sync_group"
          "universal_group"
          "universal_player"
        ];
      };

      services.home-assistant.extraComponents = ["music_assistant"];

      systemd.services.ttyd.serviceConfig = {
        Restart = "always";
        RestartSec = "5s";
      };

      systemd.services.nzbget.serviceConfig = {
        UMask = "0002";
        SupplementaryGroups = ["media_users"];
        ExecStop = lib.mkForce "${config.services.nzbget.package}/bin/nzbget --quit --configfile /var/lib/nzbget/nzbget.conf";
      };

      systemd.tmpfiles.rules = [
        "d /var/lib/nzbget/downloads/completed/Movies 2775 nzbget media_users - -"
        "d /var/lib/nzbget/downloads/completed/Music 2775 nzbget media_users - -"
        "d /var/lib/nzbget/scripts 2775 nzbget media_users - -"
      ];

      systemd.services.radarr = {
        serviceConfig = {
          SupplementaryGroups = ["media_users"];
          UMask = lib.mkForce "0002";
        };
        unitConfig.RequiresMountsFor = [
          "/mnt/nas/media/Movies"
          "/var/lib/nzbget/downloads/completed"
        ];
      };

      systemd.services.lidarr = {
        serviceConfig = {
          SupplementaryGroups = ["media_users"];
          UMask = lib.mkForce "0002";
        };
        unitConfig.RequiresMountsFor = [
          "/mnt/nas/media/Music"
          "/var/lib/nzbget/downloads/completed"
        ];
      };

      systemd.services.prowlarr.serviceConfig.SupplementaryGroups = ["media_users"];

      systemd.services.music-assistant = {
        after = [
          "homelab-netns.service"
          "home-assistant.service"
          "minidlna.service"
        ];
        requires = ["homelab-netns.service"];
        wants = [
          "home-assistant.service"
          "minidlna.service"
        ];
        unitConfig.RequiresMountsFor = ["/mnt/nas/media/Music"];
        serviceConfig = {
          NetworkNamespacePath = "/run/netns/homelab";
          SupplementaryGroups = ["media_users"];
        };
      };

      users.users.nzbget.extraGroups = ["media_users"];
      users.users.radarr.extraGroups = ["media_users"];
      users.users.lidarr.extraGroups = ["media_users"];

      users.groups.wellness = {};
      users.users.wellness = {
        isSystemUser = true;
        group = "wellness";
      };

      systemd.services.wellness-db-init = {
        description = "Initialize My Wellness Compass PostgreSQL schema";
        after = ["postgresql.service"];
        requires = ["postgresql.service"];
        wantedBy = ["multi-user.target"];
        serviceConfig = {
          Type = "oneshot";
          User = "wellness";
          Group = "wellness";
          ExecStart = ''${config.services.postgresql.package}/bin/psql postgresql:///wellness?host=/run/postgresql -f ${wellnessCompass}/lib/my-wellness-compass/server/schema.sql'';
        };
      };

      systemd.services.wellness-api = {
        description = "My Wellness Compass API";
        after = [
          "network-online.target"
          "postgresql.service"
          "wellness-db-init.service"
        ];
        wants = [
          "network-online.target"
          "wellness-db-init.service"
        ];
        wantedBy = ["multi-user.target"];
        serviceConfig = {
          ExecStart = "${wellnessCompass}/bin/wellness-api";
          User = "wellness";
          Group = "wellness";
          Environment = [
            "DATABASE_URL=postgresql:///wellness?host=/run/postgresql"
            "PORT=3001"
          ];
          Restart = "always";
          RestartSec = "5s";
        };
      };

      systemd.services.wellness-web = {
        description = "My Wellness Compass web frontend";
        after = [
          "network-online.target"
          "wellness-api.service"
        ];
        wants = [
          "network-online.target"
          "wellness-api.service"
        ];
        wantedBy = ["multi-user.target"];
        serviceConfig = {
          ExecStart = "${pkgs.caddy}/bin/caddy run --config ${wellnessCaddyfile} --adapter caddyfile";
          User = "wellness";
          Group = "wellness";
          Restart = "always";
          RestartSec = "5s";
        };
      };

      systemd.services.pi-remote-web-ui = {
        description = "pi remote web UI";
        after = ["network-online.target"];
        wants = ["network-online.target"];
        wantedBy = ["multi-user.target"];
        serviceConfig = {
          ExecStart = "${piRemoteWebUi}/bin/pi-remote-web-ui";
          WorkingDirectory = config.homelab.controlPlane.defaultFlake;
          User = "tanmay";
          Group = "users";
          Environment = [
            "HOME=/home/tanmay"
          ];
          Restart = "always";
          RestartSec = "5s";
        };
      };

      systemd.services.forgejo-bootstrap-admin = {
        description = "Bootstrap Forgejo admin account";
        after = [
          "forgejo.service"
          "postgresql.service"
        ];
        requires = [
          "forgejo.service"
          "postgresql.service"
        ];
        wantedBy = ["multi-user.target"];
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${forgejoAdminBootstrap}";
        };
      };

      homelab.backups.items.wellness = {
        label = "my wellness compass data";
        services = [
          "wellness-api.service"
          "wellness-web.service"
          "postgresql.service"
        ];
        recoveryNotes = [
          "Restore the PostgreSQL logical dump so the wellness database contents are recovered before starting wellness-api.service."
          "Rebuild the system to restore the packaged application code and frontend assets."
        ];
      };

      homelab.backups.items.forgejo = {
        label = "forgejo data";
        paths = ["/var/lib/forgejo"];
        requiredSecrets = ["/run/secrets/forgejo-initial-admin-password"];
        services = [
          "forgejo.service"
          "postgresql.service"
        ];
        recoveryNotes = [
          "Restore /var/lib/forgejo before starting forgejo.service so repositories, attachments, and generated app secrets are present."
          "Restore the PostgreSQL logical dump so the forgejo database contents are recovered before starting forgejo.service."
          "Ensure /run/secrets/forgejo-initial-admin-password exists if the bootstrap admin account still needs to be created on a rebuilt host."
        ];
      };

      homelab.backups.items.music-assistant = {
        label = "music assistant state";
        paths = ["/var/lib/music-assistant"];
        services = ["music-assistant.service"];
        recoveryNotes = [
          "Restore /var/lib/music-assistant before starting music-assistant.service so provider, Home Assistant, library, and player configuration is preserved."
          "After a fresh setup, add /mnt/nas/media/Music as a local filesystem music provider and configure the Home Assistant and Denon/HEOS or DLNA providers in the Music Assistant UI if they were not restored."
        ];
      };

      homelab.backups.items.media-automation = {
        label = "arr stack and nzbget state";
        paths = [
          "/var/lib/nzbget"
          "/var/lib/radarr"
          "/var/lib/lidarr"
          "/var/lib/prowlarr"
        ];
        services = [
          "nzbget.service"
          "radarr.service"
          "lidarr.service"
          "prowlarr.service"
        ];
        recoveryNotes = [
          "Restore the app state directories before starting the media automation services so app databases, download history, and UI-managed settings are available."
          "Radarr should import into /mnt/nas/media/Movies and Lidarr should import into /mnt/nas/media/Music after the NAS media mount is available again."
          "Reconnect Prowlarr to Radarr, Lidarr, and NZBGet through their UIs or APIs if those app-level links are not preserved by the restored state."
        ];
      };

      nixpkgs.config.allowUnfreePredicate = pkg:
        builtins.elem (lib.getName pkg) ["unrar"];

      environment.systemPackages = with pkgs; [
        piRemoteWebUi
        wellnessCompass
        (writeShellScriptBin "beet-nas" ''
          set -euo pipefail
          tmp=$(mktemp --suffix=.yaml)
          trap 'rm -f "$tmp"' EXIT
          cat ${beetsConfig} > "$tmp"
          if [ -f /run/secrets/beets-acoustid-api-key ]; then
            printf '\nacoustid:\n  apikey: "%s"\n' "$(cat /run/secrets/beets-acoustid-api-key)" >> "$tmp"
          fi
          export PATH="${chromaprint}/bin:$PATH"
          exec ${beets}/bin/beet --config "$tmp" "$@"
        '')
      ];

      homelab.aiFirewall = {
        lanTcpPorts = [];
        lanUdpPorts = [];
        vpnTcpPorts = [];
        vpnUdpPorts = [];
      };
    })
  ];
}
