{
  config,
  lib,
  pkgs,
  inputs,
  ...
}: let
  isDawnstar = config.networking.hostName == "dawnstar";
  wellnessPackages = inputs.wellness-compass.packages.${pkgs.system};
  wellnessServer = wellnessPackages.server;
  wellnessFrontend = wellnessPackages.frontend;
  wellnessStagingPackages = inputs.wellness-compass-staging.packages.${pkgs.system};
  wellnessStagingServer = wellnessStagingPackages.server;
  wellnessStagingFrontend = wellnessStagingPackages.frontend;
  broccoliLabsZeroSite = inputs.broccoli-labs-zero.packages.${pkgs.system}.default;
  wellnessCaddyfileFor = name: port: frontend: apiPort: pkgs.writeText "${name}-caddyfile" ''
    :${toString port} {
      root * ${frontend}
      encode zstd gzip

      route {
        @api path /api/*
        reverse_proxy @api 127.0.0.1:${toString apiPort}

        try_files {path} /index.html
        file_server
      }
    }
  '';
  wellnessCaddyfile = wellnessCaddyfileFor "wellness" 8081 wellnessFrontend 3001;
  wellnessStagingCaddyfile = wellnessCaddyfileFor "wellness-staging" 18081 wellnessStagingFrontend 13001;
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
  nfcMusicProxyPython = pkgs.python3.withPackages (ps: [ps.aiohttp]);
  nfcMusicProxySrc = ../source-code/nfc-music-proxy;
  wgOnboardPython = pkgs.python3.withPackages (ps: with ps; [aiohttp qrcode pillow]);
  wgOnboardSrc = ../source-code/wg-onboard;
  # Pubkey of the VPS WireGuard hub. Single source of truth lives in dawnstar's
  # peer entry below (this picks the head peer's publicKey).
  vpsWgPublicKey = (lib.head config.homelab.core.network.vpn.wireguard.peers).publicKey;
  configRepoPath = "/home/tanmay/nix-homelab-one";
  wgPeersFile = "${configRepoPath}/homelab/wireguard-peers.json";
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
  beetNasScript = pkgs.writeShellScriptBin "beet-nas" ''
    set -euo pipefail
    tmp=$(mktemp --suffix=.yaml)
    trap 'rm -f "$tmp"' EXIT
    cat ${beetsConfig} > "$tmp"
    if [ -f /run/secrets/beets-acoustid-api-key ]; then
      printf '\nacoustid:\n  apikey: "%s"\n' "$(cat /run/secrets/beets-acoustid-api-key)" >> "$tmp"
    fi
    export PATH="${pkgs.chromaprint}/bin:$PATH"
    exec ${pkgs.beets}/bin/beet --config "$tmp" "$@"
  '';

  slskdImportScript = pkgs.writeShellScriptBin "slskd-import" ''
        set -uo pipefail
        SOURCE=/var/lib/slskd/downloads
        if [ ! -d "$SOURCE" ]; then
          echo "[slskd-import] $SOURCE missing; nothing to do"
          exit 0
        fi

        # Skip top-level dirs touched in the last 60s so we never grab a
        # transfer that slskd is still finalising. slskd promotes finished
        # files from incomplete/ atomically, but a multi-file album may
        # land in stages and we want every file in place first.
        mapfile -t targets < <(find "$SOURCE" -mindepth 1 -maxdepth 1 -type d -mmin +1)

        if [ "''${#targets[@]}" -eq 0 ]; then
          echo "[slskd-import] no settled downloads to import"
          exit 0
        fi

        for dir in "''${targets[@]}"; do
          audio_count=$(find "$dir" -type f \
            \( -iname '*.mp3' -o -iname '*.flac' -o -iname '*.m4a' \
            -o -iname '*.ogg' -o -iname '*.opus' -o -iname '*.wav' \
            -o -iname '*.aac' -o -iname '*.wma' \) | wc -l)

          if [ "$audio_count" -eq 0 ]; then
            echo "[slskd-import] $dir has no audio files; skipping"
            continue
          fi

          echo "[slskd-import] importing $dir ($audio_count audio file(s)) as singleton track(s)"
          remaining_audio() {
            find "$dir" -type f \
              \( -iname '*.mp3' -o -iname '*.flac' -o -iname '*.m4a' \
              -o -iname '*.ogg' -o -iname '*.opus' -o -iname '*.wav' \
              -o -iname '*.aac' -o -iname '*.wma' \) "$@"
          }

          # slskd is primarily used for one-off songs, often downloaded
          # from compilation folders. Import as singleton recordings first
          # so beets can fingerprint/tag a track without requiring the
          # entire album to be present. The singleton path still uses
          # Artist/Album/Track below.
          if ${beetNasScript}/bin/beet-nas import -m -q -s -I "$dir"; then
            # Singleton MusicBrainz matches can preserve source compilation
            # metadata. For recently imported slskd files, prefer a regular
            # artist album that also contains the matched recording, then
            # rewrite tags and move again into Artist/Album/Track.
            ${pkgs.python3}/bin/python3 - <<'PY'
    import json
    import os
    import re
    import subprocess
    import time
    import urllib.parse
    import urllib.request

    beet = ${builtins.toJSON "${beetNasScript}/bin/beet-nas"}
    root = "/mnt/nas/media/Music"
    ua = "nix-homelab-slskd-import/1.0"


    def beet_lines(args):
        return subprocess.check_output([beet, *args], text=True, stderr=subprocess.DEVNULL).splitlines()


    def beet_modify(path, updates):
        args = [beet, "modify", "-y", "-m", f"path:{path}"]
        args += [f"{k}={v}" for k, v in updates.items() if v not in (None, "")]
        subprocess.run(args, check=False)


    def mb_json(url):
        req = urllib.request.Request(url, headers={"User-Agent": ua})
        with urllib.request.urlopen(req, timeout=20) as resp:
            return json.load(resp)


    def norm(s):
        return re.sub(r"[^a-z0-9]+", "", (s or "").lower())


    def choose_release(recording_id, artist):
        url = f"https://musicbrainz.org/ws/2/recording/{recording_id}?inc=artists+releases+release-groups+media&fmt=json"
        data = mb_json(url)
        artist_norm = norm(artist)
        releases = data.get("releases") or []
        ranked = []
        for rel in releases:
            rg = rel.get("release-group") or {}
            primary = rg.get("primary-type") or ""
            title = rel.get("title") or ""
            rel_artist = " ".join((c.get("name") or "") for c in rel.get("artist-credit") or [])
            rel_artist_norm = norm(rel_artist)
            track_no = None
            for medium in rel.get("media") or []:
                for tr in medium.get("track") or []:
                    if tr.get("recording", {}).get("id") == recording_id or tr.get("id") == rel.get("track-id"):
                        track_no = tr.get("number")
                        break
                if track_no:
                    break
            if not track_no:
                # MusicBrainz often embeds the matching track in a singleton
                # search result as rel.media[].track[0].
                media = rel.get("media") or []
                if media and media[0].get("track"):
                    track_no = media[0]["track"][0].get("number")
            score = 0
            if primary == "Album": score += 100
            elif primary == "EP": score += 60
            elif primary == "Single": score += 40
            if rel_artist_norm and (rel_artist_norm in artist_norm or artist_norm in rel_artist_norm): score += 50
            if norm(title).startswith("now") or "various" in rel_artist_norm: score -= 80
            if rel.get("country") in ("US", "XW", "XE"): score += 8
            date = rel.get("date") or "9999"
            ranked.append((score, date, rel, track_no, rel_artist))
        if not ranked:
            return None
        ranked.sort(key=lambda x: (-x[0], x[1]))
        return ranked[0]

    cutoff = time.time() - 15 * 60
    for base, _, names in os.walk(root):
        for name in names:
            if not name.lower().endswith((".mp3", ".flac", ".m4a", ".ogg", ".opus", ".wav", ".aac", ".wma")):
                continue
            path = os.path.join(base, name)
            try:
                if os.path.getmtime(path) < cutoff:
                    continue
                line = "\n".join(beet_lines(["ls", "-f", "$path\t$mb_trackid\t$artist\t$title\t$album", f"path:{path}"]))
            except Exception:
                continue
            if not line:
                continue
            fields = line.split("\t")
            if len(fields) < 5:
                continue
            _, mb_trackid, artist, title, album = fields[:5]
            if not mb_trackid:
                continue
            try:
                chosen = choose_release(mb_trackid, artist)
            except Exception as e:
                print(f"[slskd-import] MusicBrainz canonical lookup failed for {path}: {e}")
                continue
            if not chosen:
                continue
            score, date, rel, track_no, rel_artist = chosen
            rg = rel.get("release-group") or {}
            if rel.get("title") == album and score < 100:
                continue
            updates = {
                "album": rel.get("title"),
                "albumartist": rel_artist or artist,
                "track": str(track_no).zfill(2) if track_no and str(track_no).isdigit() else track_no,
                "year": (rel.get("date") or "")[:4],
                "mb_albumid": rel.get("id"),
                "mb_releasegroupid": rg.get("id"),
            }
            print(f"[slskd-import] canonicalizing {title}: {album} -> {updates['album']}")
            beet_modify(path, updates)
    PY

            # quiet_fallback=skip leaves anything beets cannot identify in
            # the download tree. Move those audio files into an explicit
            # Unknown/Unknown bucket rather than leaving them stranded.
            unknown_dir=/mnt/nas/media/Music/Unknown/Unknown
            install -d -m 2775 -o tanmay -g media_users "$unknown_dir"
            while IFS= read -r -d ''' src; do
              base=$(basename "$src")
              dst="$unknown_dir/$base"
              if [ -e "$dst" ]; then
                stem="''${base%.*}"
                ext="''${base##*.}"
                dst="$unknown_dir/$stem-$(date +%s).$ext"
              fi
              echo "[slskd-import] moving unidentified track to $dst"
              if mv "$src" "$dst"; then
                chown tanmay:media_users "$dst" || true
                chmod 0664 "$dst" || true
              fi
            done < <(remaining_audio -print0)

            # Remove empty download directories, but keep non-audio leftovers
            # like cover art or notes for manual review.
            find "$dir" -type d -empty -delete 2>/dev/null || true
          else
            echo "[slskd-import] beet-nas singleton import failed for $dir; leaving in place"
          fi
        done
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
      quiet_fallback: skip

    paths:
      default: $albumartist/$album/$track - $title
      singleton: $artist/$album/$track - $title
      comp: Compilations/$album/$track - $title

    match:
      strong_rec_thresh: 0.15
      medium_rec_thresh: 0.25

    plugins:
      - musicbrainz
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

      homelab.core.domains.zones."brolabs.ai" = {
        provider = "cloudflare";
        account = "brolabs";
        publicProxied = true;
        credentialsFile = config.homelab.core.secrets.materialization.cloudflare.credentialsFile;
        acmeCredentialsFile = config.homelab.core.secrets.materialization.cloudflare.credentialsFile;
        vpsRecord.enable = false;
      };

      homelab.services.services = {
        "nas.mundus.in" = {
          access = "lan+vpn";
          upstream = "http://10.27.0.10:8181";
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

        "auth.mundus.in" = {
          access = "public";
          upstream = "http://127.0.0.1:9093";
          websockets = true;
        };

        "slskd.mundus.in" = {
          access = "lan";
          upstream = "http://127.0.0.1:5030";
          websockets = true;
        };

        "music.mundus.in" = {
          access = "lan+vpn";
          # Music Assistant runs in the homelab netns; nginx is in the host
          # namespace, so reach it via the netns LAN IP rather than 127.0.0.1.
          upstream = "http://10.27.0.2:8095";
          websockets = true;
        };
      };

      homelab.services.apps = {
        "ha-status.mundus.in" = {
          access = "public";
          upstream = "http://127.0.0.1:8091";
          websockets = false;
        };

        "www.brolabs.ai" = {
          access = "public";
          upstream = "http://127.0.0.1:18123";
          websockets = false;
        };

        "brolabs.ai" = {
          access = "public";
          upstream = "http://127.0.0.1:18123";
          websockets = false;
          extraNginxConfig = ''
            return 301 https://www.brolabs.ai$request_uri;
          '';
        };

        "pi.mundus.in" = {
          access = "lan+vpn";
          upstream = "http://127.0.0.1:8080";
          websockets = true;
        };

        "agents.mundus.in" = {
          # Stable host-local agent-registry endpoint used by agent-tracker
          # cross-host discovery/delivery. Keep this on the existing service at
          # 8097; the extension canary uses agent-registry-canary.mundus.in.
          # This endpoint is intentionally LAN/VPN-only while registry auth is
          # disabled.
          access = "lan+vpn";
          upstream = "http://127.0.0.1:8097";
          websockets = false;
        };

        "temp.mundus.in" = {
          access = "lan";
          upstream = "http://127.0.0.1:8791";
          websockets = false;
          enableACME = false;
          forceSSL = false;
        };

        "wellness.mundus.in" = {
          access = "lan+vpn";
          upstream = "http://127.0.0.1:8081";
          websockets = false;
        };

        "test-wellness.mundus.in" = {
          access = "lan+vpn";
          upstream = "http://127.0.0.1:18081";
          websockets = false;
        };

        "register.mundus.in" = {
          access = "lan+vpn";
          upstream = "http://127.0.0.1:8096";
          websockets = false;
        };

        "nfc-player.mundus.in" = {
          access = "lan+vpn";
          upstream = "http://127.0.0.1:8090";
          websockets = false;
          # ESP32 clients and simple health probes use plain HTTP; do not let
          # nginx turn those requests into HTTPS redirects. Still bind HTTPS
          # explicitly so browser requests do not fall through to nginx's first
          # SSL vhost (dashboard.mundus.in).
          forceSSL = false;
          extraNginxConfig = ''
            listen 0.0.0.0:443 ssl;
            listen [::0]:443 ssl;
            http2 on;
            ssl_certificate /var/lib/acme/nfc-player.mundus.in/fullchain.pem;
            ssl_certificate_key /var/lib/acme/nfc-player.mundus.in/key.pem;
            ssl_trusted_certificate /var/lib/acme/nfc-player.mundus.in/chain.pem;
          '';
        };
      };
    }

    (lib.mkIf isDawnstar {
      homelab.mqtt.enable = true;
      homelab.lan-dashboard.enable = true;
      homelab.helloWorld.enable = true;

      services.nginx.virtualHosts."broccoli-labs-zero-local" = {
        listen = [
          {
            addr = "127.0.0.1";
            port = 18123;
          }
        ];
        locations."/" = {
          root = broccoliLabsZeroSite;
          extraConfig = ''
            try_files $uri $uri/ /index.html =404;
          '';
        };
        extraConfig = ''
          access_log off;
        '';
      };

      homelab.authelia = {
        enable = true;
        publish.access = "public";
      };

      homelab.home-assistant = {
        enable = true;
        trustedProxies = [
          "127.0.0.1"
          "10.27.0.1"
        ];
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

      services.slskd = {
        enable = true;
        # Run slskd with `media_users` as primary group so files it
        # writes under /var/lib/slskd inherit that group, letting the
        # tanmay-owned slskd-import.service tag and move them into the
        # NAS without needing an extra chown step or relaxed file modes.
        group = "media_users";
        # Passive mode: no inbound port forwarding. Soulseek's central
        # relay handles peer pairing when the listen port is unreachable
        # from the public internet, so we never expose 50300 outside this
        # host. Connectivity is slightly worse than active mode but the
        # public attack surface stays at zero.
        openFirewall = false;
        environmentFile = config.sops.secrets.slskd-env.path;
        settings = {
          shares = {
            # Read-only share: slskd's systemd unit applies ReadOnlyPaths
            # for every entry here, so peers can only download what is
            # already on the NAS. The label `[Music]` is the friendly name
            # other Soulseek users see; the path after it is the real
            # mount the daemon walks.
            directories = ["[Music]/mnt/nas/media/Music"];
            filters = [
              "\\.ini$"
              "Thumbs\\.db$"
              "\\.DS_Store$"
              "\\.nfo$"
              "\\.lrc$"
              "\\.cue$"
              "@eaDir"
            ];
          };
          soulseek = {
            description = "homelab slskd (read-only music share)";
            listen_port = 50300;
          };
          global.upload = {
            # Cap upload concurrency and bandwidth so peer activity
            # cannot saturate the home uplink. download is left at slskd
            # defaults; tune in the UI if needed.
            slots = 5;
            speed_limit = 1024;
          };
          filters.search.request = ["^.{1,2}$"];
          directories = {
            incomplete = "/var/lib/slskd/incomplete";
            downloads = "/var/lib/slskd/downloads";
          };
        };
      };

      services.music-assistant = {
        enable = true;
        openFirewall = true;
        providers = [
          "airplay"
          "builtin"
          "chromecast"
          "dlna"
          "filesystem_local"
          "hass"
          "hass_players"
          "heos"
          "lastfm_scrobble"
          "radiobrowser"
          "sendspin"
          "sync_group"
          "universal_group"
          "universal_player"
        ];
      };

      services.home-assistant.extraComponents = ["music_assistant"];

      systemd.services.nzbget.serviceConfig = {
        UMask = "0002";
        SupplementaryGroups = ["media_users"];
        ExecStop = lib.mkForce "${config.services.nzbget.package}/bin/nzbget --quit --configfile /var/lib/nzbget/nzbget.conf";
      };

      systemd.tmpfiles.rules = [
        "d /var/lib/nzbget/downloads/completed/Movies 2775 nzbget media_users - -"
        "d /var/lib/nzbget/downloads/completed/Music 2775 nzbget media_users - -"
        "d /var/lib/nzbget/scripts 2775 nzbget media_users - -"
        "d /var/lib/slskd/incomplete 2770 slskd media_users - -"
        "d /var/lib/slskd/downloads 2770 slskd media_users - -"
      ];

      systemd.services.radarr = {
        serviceConfig = {
          ExecCondition = "${pkgs.runtimeShell} -c 'grep -q \" /mnt/nas/media nfs\" /proc/mounts'";
          SupplementaryGroups = ["media_users"];
          UMask = lib.mkForce "0002";
        };
        unitConfig.RequiresMountsFor = [
          "/var/lib/nzbget/downloads/completed"
        ];
      };

      systemd.services.lidarr = {
        serviceConfig = {
          ExecCondition = "${pkgs.runtimeShell} -c 'grep -q \" /mnt/nas/media nfs\" /proc/mounts'";
          SupplementaryGroups = ["media_users"];
          UMask = lib.mkForce "0002";
        };
        unitConfig.RequiresMountsFor = [
          "/var/lib/nzbget/downloads/completed"
        ];
      };

      systemd.services.prowlarr.serviceConfig.SupplementaryGroups = ["media_users"];

      systemd.services.slskd = {
        serviceConfig = {
          ExecCondition = "${pkgs.runtimeShell} -c 'grep -q \" /mnt/nas/media nfs\" /proc/mounts'";
          # 0770 keeps the state dir off-limits to other users while
          # still letting media_users (slskd-import runs as tanmay)
          # walk and remove finished download dirs. UMask=0002 makes
          # newly written files group-writable so the tagger/mover can
          # delete or rename them.
          StateDirectoryMode = "0770";
          UMask = "0002";
        };
      };

      systemd.paths.slskd-import = {
        description = "Watch slskd downloads for completed transfers";
        wantedBy = ["multi-user.target"];
        pathConfig = {
          PathModified = "/var/lib/slskd/downloads";
          Unit = "slskd-import.service";
        };
      };

      systemd.timers.slskd-import = {
        description = "Periodically import settled slskd downloads";
        wantedBy = ["timers.target"];
        timerConfig = {
          OnBootSec = "2min";
          OnUnitInactiveSec = "1min";
          Unit = "slskd-import.service";
        };
      };

      systemd.services.slskd-import = {
        description = "Tag slskd downloads and move them into the NAS music library";
        after = ["slskd.service"];
        serviceConfig = {
          ExecCondition = "${pkgs.runtimeShell} -c 'grep -q \" /mnt/nas/media nfs\" /proc/mounts'";
          Type = "oneshot";
          User = "tanmay";
          Group = "media_users";
          UMask = "0002";
          Environment = ["HOME=/home/tanmay"];
          ExecStart = "${slskdImportScript}/bin/slskd-import";
        };
      };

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
        serviceConfig = {
          ExecCondition = "${pkgs.runtimeShell} -c 'grep -q \" /mnt/nas/media nfs\" /proc/mounts'";
          # The upstream Music Assistant module hardens with ProcSubset=pid and
          # ProtectProc=invisible, which hides /proc/mounts from ExecCondition.
          # Keep /proc/mounts visible so the NAS-media guard can work.
          ProcSubset = lib.mkForce "all";
          ProtectProc = lib.mkForce "default";
          NetworkNamespacePath = "/run/netns/homelab";
          SupplementaryGroups = ["media_users"];
          # Override the host's /etc/resolv.conf (which points at 127.0.0.53,
          # the systemd-resolved stub running in the host namespace and
          # unreachable from inside the homelab netns). Use the dnsmasq
          # served by homelab.core.network.router on the netns gateway instead.
          BindReadOnlyPaths = [
            "${pkgs.writeText "music-assistant-resolv.conf" "nameserver 10.27.0.1\noptions edns0 trust-ad\n"}:/etc/resolv.conf"
          ];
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
          ExecStart = ''${config.services.postgresql.package}/bin/psql postgresql:///wellness?host=/run/postgresql -f ${wellnessServer}/share/wellness-compass/schema.sql'';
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
          ExecStart = "${wellnessServer}/bin/wellness-server";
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

      systemd.services.wellness-staging-db-init = {
        description = "Initialize My Wellness Compass staging PostgreSQL schema";
        after = ["postgresql.service"];
        requires = ["postgresql.service"];
        wantedBy = ["multi-user.target"];
        serviceConfig = {
          Type = "oneshot";
          User = "wellness";
          Group = "wellness";
          ExecStart = ''${config.services.postgresql.package}/bin/psql postgresql:///wellness_staging?host=/run/postgresql -f ${wellnessStagingServer}/share/wellness-compass/schema.sql'';
        };
      };

      systemd.services.wellness-staging-api = {
        description = "My Wellness Compass staging API";
        after = [
          "network-online.target"
          "postgresql.service"
          "wellness-staging-db-init.service"
        ];
        wants = [
          "network-online.target"
          "wellness-staging-db-init.service"
        ];
        wantedBy = ["multi-user.target"];
        serviceConfig = {
          ExecStart = "${wellnessStagingServer}/bin/wellness-server";
          User = "wellness";
          Group = "wellness";
          Environment = [
            "DATABASE_URL=postgresql:///wellness_staging?host=/run/postgresql"
            "PORT=13001"
            "ALLOWED_ORIGINS=https://test-wellness.mundus.in"
            "NODE_ENV=production"
          ];
          Restart = "always";
          RestartSec = "5s";
        };
      };

      systemd.services.wellness-staging-web = {
        description = "My Wellness Compass staging web frontend";
        after = [
          "network-online.target"
          "wellness-staging-api.service"
        ];
        wants = [
          "network-online.target"
          "wellness-staging-api.service"
        ];
        wantedBy = ["multi-user.target"];
        serviceConfig = {
          ExecStart = "${pkgs.caddy}/bin/caddy run --config ${wellnessStagingCaddyfile} --adapter caddyfile";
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
          WorkingDirectory = config.homelab.core.controlPlane.defaultFlake;
          User = "tanmay";
          Group = "users";
          Environment = [
            "HOME=/home/tanmay"
          ];
          Restart = "always";
          RestartSec = "5s";
        };
      };

      users.groups.nfc-music-proxy = {};
      users.users.nfc-music-proxy = {
        isSystemUser = true;
        group = "nfc-music-proxy";
        description = "NFC Music Proxy service user";
      };

      systemd.services.nfc-music-proxy = {
        description = "NFC Music Proxy (ESP32 -> Music Assistant bridge)";
        after = ["network-online.target" "music-assistant.service"];
        wants = ["network-online.target" "music-assistant.service"];
        wantedBy = ["multi-user.target"];
        serviceConfig = {
          ExecStart = "${nfcMusicProxyPython}/bin/python3 ${nfcMusicProxySrc}/proxy.py";
          User = "nfc-music-proxy";
          Group = "nfc-music-proxy";
          StateDirectory = "nfc-music-proxy";
          StateDirectoryMode = "0750";
          Environment = [
            # Bind on every interface so the ESP32 on the homelab LAN can hit
            # the proxy directly (avoids the nginx HTTPS redirect). The LAN
            # firewall (homelab.extension.firewallRequests.lanTcpPorts below) is the gate;
            # upstream traffic stays out by default.
            "LISTEN_HOST=0.0.0.0"
            "LISTEN_PORT=8090"
            "MA_BASE_URL=http://10.27.0.2:8095"
            "MA_TOKEN_FILE=/run/secrets/music-assistant-token"
            "PROXY_TOKEN_FILE=/run/secrets/nfc-music-proxy-token"
            "TAGS_FILE=/var/lib/nfc-music-proxy/tags.json"
            "HEOS_HOST=192.168.0.53"
            "HEOS_PORT=1255"
          ];
          Restart = "always";
          RestartSec = "5s";
          NoNewPrivileges = true;
          PrivateTmp = true;
          ProtectHome = true;
          ProtectSystem = "strict";
          ProtectKernelTunables = true;
          ProtectKernelModules = true;
          ProtectControlGroups = true;
          RestrictAddressFamilies = ["AF_UNIX" "AF_INET" "AF_INET6"];
        };
      };

      homelab.backups.items.nfc-music-proxy = {
        label = "nfc music proxy tag bindings";
        paths = ["/var/lib/nfc-music-proxy"];
        services = ["nfc-music-proxy.service"];
        recoveryNotes = [
          "Restore /var/lib/nfc-music-proxy/tags.json before starting nfc-music-proxy.service so tag-to-media bindings persist."
        ];
      };

      systemd.services.wg-onboard = {
        description = "WireGuard peer onboarding web UI";
        after = ["network-online.target"];
        wants = ["network-online.target"];
        wantedBy = ["multi-user.target"];
        path = [pkgs.wireguard-tools];
        serviceConfig = {
          ExecStart = "${wgOnboardPython}/bin/python3 ${wgOnboardSrc}/server.py";
          User = "tanmay";
          Group = "users";
          Environment = [
            "HOME=/home/tanmay"
            "LISTEN_HOST=127.0.0.1"
            "LISTEN_PORT=8096"
            "PEERS_FILE=${wgPeersFile}"
            "SERVER_PUBLIC_KEY=${vpsWgPublicKey}"
            "VPS_ENDPOINT_HOST=vps.mundus.in"
            "VPS_ENDPOINT_PORT=51820"
            "VPN_CIDR=10.80.0.0/24"
            "SERVER_VPN_IP=10.80.0.1"
            "HOMELAB_LAN_CIDR=10.27.0.0/24"
            "UPSTREAM_LAN_CIDR=192.168.0.0/24"
            "DNS_SERVER=10.27.0.1"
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

      homelab.backups.items.slskd = {
        label = "slskd state and downloads";
        paths = ["/var/lib/slskd"];
        services = ["slskd.service"];
        requiredSecrets = ["/run/secrets/slskd-env"];
        recoveryNotes = [
          "Restore /var/lib/slskd before starting slskd.service so the share index, transfer history, and any in-flight downloads are preserved."
          "/run/secrets/slskd-env must contain SLSKD_SLSK_USERNAME, SLSKD_SLSK_PASSWORD, SLSKD_USERNAME, and SLSKD_PASSWORD or the daemon will refuse to start."
        ];
      };

      nixpkgs.config.allowUnfreePredicate = pkg:
        builtins.elem (lib.getName pkg) ["unrar"];

      environment.systemPackages = with pkgs; [
        piRemoteWebUi
        wellnessServer
        beetNasScript
        slskdImportScript
        (writeShellScriptBin "sync-ma-playlists" ''
          set -euo pipefail
          if [ "''${1:-}" = "--help" ] || [ "''${1:-}" = "-h" ]; then
            cat <<'EOF'
          Usage: sync-ma-playlists [SYNC_OPTIONS...]

          Sync root-level NAS/Music Assistant M3U playlists to MiniDLNA and
          trigger Music Assistant playlist import when files changed.

          Defaults added by this wrapper:
            --target root
            --prune-non-target
            --restart-minidlna
            --wait-music-assistant

          Token lookup for Music Assistant sync:
            MUSIC_ASSISTANT_TOKEN, then /run/secrets/music-assistant-token

          Underlying tool help:
          EOF
          fi
          exec ${python3}/bin/python ${../scripts/sync-ma-minidlna-playlists.py} \
            --target root \
            --prune-non-target \
            --restart-minidlna \
            --wait-music-assistant \
            "$@"
        '')
        (writeShellScriptBin "create-music-playlist" ''
          set -euo pipefail

          usage() {
            cat <<'EOF'
          Usage: create-music-playlist [--append] PLAYLIST_NAME TRACK...

          Create or replace /mnt/nas/media/Music/PLAYLIST_NAME.m3u, then run
          sync-ma-playlists so MiniDLNA and Music Assistant pick it up.

          TRACK may be an absolute path under /mnt/nas/media/Music or a path
          relative to /mnt/nas/media/Music.

          Examples:
            create-music-playlist "Best of MJ" \
              "Michael Jackson/Dangerous (1991)/01 - Jam.flac" \
              "Michael Jackson/Dangerous (1991)/02 - Why You Wanna Trip on Me.flac"

            create-music-playlist --append "Best of MJ" "/mnt/nas/media/Music/Michael Jackson/Dangerous (1991)/03 - In the Closet.flac"
          EOF
          }

          append=0
          if [ "''${1:-}" = "--help" ] || [ "''${1:-}" = "-h" ]; then
            usage
            exit 0
          fi
          if [ "''${1:-}" = "--append" ]; then
            append=1
            shift
          fi
          if [ "$#" -lt 2 ]; then
            usage >&2
            exit 2
          fi

          playlist_name="$1"
          shift

          ${python3}/bin/python - "$playlist_name" "$append" "$@" <<'PY'
          import os
          import re
          import sys
          from pathlib import Path

          music_root = Path("/mnt/nas/media/Music").resolve()
          audio_exts = {".flac", ".mp3", ".m4a", ".aac", ".ogg", ".opus", ".wav"}

          name = sys.argv[1]
          append = sys.argv[2] == "1"
          tracks = sys.argv[3:]

          def safe_playlist_filename(value: str) -> str:
              cleaned = re.sub(r"[\\/:*?\"<>|]+", " - ", value).strip()
              cleaned = re.sub(r"\s+", " ", cleaned)
              return f"{cleaned or 'Untitled'}.m3u"

          def resolve_track(raw: str) -> Path:
              candidate = Path(raw).expanduser()
              if not candidate.is_absolute():
                  candidate = music_root / candidate
              resolved = candidate.resolve(strict=False)
              if not resolved.exists():
                  raise SystemExit(f"track does not exist: {raw}")
              if resolved.suffix.lower() not in audio_exts:
                  raise SystemExit(f"not an audio file: {raw}")
              try:
                  resolved.relative_to(music_root)
              except ValueError as exc:
                  raise SystemExit(f"track is outside {music_root}: {raw}") from exc
              return resolved

          playlist = music_root / safe_playlist_filename(name)
          lines = []
          seen = set()
          if append and playlist.exists():
              for line in playlist.read_text(encoding="utf-8", errors="replace").splitlines():
                  stripped = line.strip()
                  if not stripped or stripped.startswith("#"):
                      continue
                  existing = resolve_track(stripped)
                  lines.append(existing)
                  seen.add(existing)

          for raw in tracks:
              track = resolve_track(raw)
              if track not in seen:
                  lines.append(track)
                  seen.add(track)

          content = ["#EXTM3U", f"#PLAYLIST:{name}"]
          for track in lines:
              rel = os.path.relpath(track, music_root)
              content.append(rel)
          playlist.write_text("\n".join(content) + "\n", encoding="utf-8")
          playlist.chmod(0o664)
          print(f"wrote {playlist} ({len(lines)} tracks)")
          PY

          exec ${python3}/bin/python ${../scripts/sync-ma-minidlna-playlists.py} \
            --target root \
            --prune-non-target \
            --restart-minidlna \
            --wait-music-assistant
        '')
      ];

      # 8090: nfc-music-proxy direct (ESP32 -> proxy without nginx/TLS).
      homelab.extension.firewallRequests.lanTcpPorts = [8090];
      homelab.extension.firewallRequests.lanUdpPorts = [];
      homelab.extension.firewallRequests.vpnTcpPorts = [8090];
      homelab.extension.firewallRequests.vpnUdpPorts = [];
    })
  ];
}
