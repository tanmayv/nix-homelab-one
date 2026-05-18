{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.homelab.core.services.lanDashboard;
  router = config.homelab.core.network.router;
  lanIp = lib.head (lib.splitString "/" router.lanAddress);
  bindIp =
    if (config.homelab.core.network.netns.enable or false) && (config.homelab.core.network.netns.runNginx or true)
    then config.homelab.core.network.netns.ip
    else lanIp;

  stateDir = "/var/lib/homelab-lan-dashboard";
  leasesFile = "/var/lib/dnsmasq/dnsmasq.leases";

  renderPage = pkgs.writeShellScript "render-lan-dashboard" ''
    set -euo pipefail

    out_dir=${lib.escapeShellArg stateDir}
    leases_file=${lib.escapeShellArg leasesFile}
    domain=${lib.escapeShellArg router.domain}
    ha_host=${lib.escapeShellArg cfg.homeAssistantHost}

    ${pkgs.coreutils}/bin/mkdir -p "$out_dir"

    tmp="$(${pkgs.coreutils}/bin/mktemp)"
    up_tmp="$(${pkgs.coreutils}/bin/mktemp)"
    down_tmp="$(${pkgs.coreutils}/bin/mktemp)"
    prev="$out_dir/traffic-prev.tsv"
    cur="$out_dir/traffic-cur.tsv"
    now="$(${pkgs.coreutils}/bin/date +%s)"
    trap '${pkgs.coreutils}/bin/rm -f "$tmp" "$up_tmp" "$down_tmp"' EXIT

    dump_set() {
      set_name="$1"
      ${pkgs.nftables}/bin/nft -j list set inet homelab_accounting "$set_name" 2>/dev/null \
        | ${pkgs.jq}/bin/jq -r '.nftables[]?.set.elem[]?.elem | [.val, (.counter.bytes // 0)] | @tsv' \
        >"$2" || true
    }

    dump_set lan_upload_v4 "$up_tmp"
    dump_set lan_download_v4 "$down_tmp"
    [ -e "$prev" ] || : >"$prev"

    leases_input=/dev/null
    if [ -r "$leases_file" ]; then
      leases_input="$leases_file"
    fi

    ${pkgs.gawk}/bin/awk \
      -v domain="$domain" \
      -v ha_host="$ha_host" \
      -v leases_file="$leases_file" \
      -v now="$now" \
      -v cur="$cur" '
        function esc(s) {
          gsub(/&/, "\\&amp;", s);
          gsub(/</, "\\&lt;", s);
          gsub(/>/, "\\&gt;", s);
          return s;
        }
        function human_rate(v) {
          if (v < 0) v = 0;
          if (v >= 1048576) return sprintf("%.1f MiB/s", v / 1048576);
          if (v >= 1024) return sprintf("%.1f KiB/s", v / 1024);
          return sprintf("%.0f B/s", v);
        }
        function rate(ip, dir,   dt, curBytes, prevBytes, r) {
          dt = now - prevTs[ip];
          if (dt <= 0) return 0;
          curBytes = (dir == "up") ? up[ip] : down[ip];
          prevBytes = (dir == "up") ? prevUp[ip] : prevDown[ip];
          r = (curBytes - prevBytes) / dt;
          return r < 0 ? 0 : r;
        }
        ARGIND == 1 { up[$1] = $2; ips[$1] = 1; next }
        ARGIND == 2 { down[$1] = $2; ips[$1] = 1; next }
        ARGIND == 3 && $1 !~ /^#/ { prevUp[$1] = $2; prevDown[$1] = $3; prevTs[$1] = $4; next }
        ARGIND == 4 {
          mac = $2; ip = $3; host = $4;
          if (host == "" || host == "*") host = "(unknown)";
          if (!(ip in seenLease)) {
            leaseIps[++leaseCount] = ip;
            seenLease[ip] = 1;
          }
          leaseHost[ip] = host;
          leaseMac[ip] = mac;
          ips[ip] = 1;
          next;
        }
        END {
          print "<!doctype html>";
          print "<html lang=\"en\"><head><meta charset=\"utf-8\" />";
          print "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\" />";
          print "<meta http-equiv=\"refresh\" content=\"30\" />";
          print "<title>LAN Clients</title>";
          print "<style>body{font-family:system-ui,Segoe UI,Roboto,Helvetica,Arial,sans-serif;margin:24px}table{border-collapse:collapse;width:100%}th,td{border:1px solid #ddd;padding:8px}th{background:#f5f5f5;text-align:left}code{background:#f2f2f2;padding:2px 4px;border-radius:4px}a{color:#0b57d0;text-decoration:none}a:hover{text-decoration:underline}.muted{color:#666}.num{text-align:right;font-variant-numeric:tabular-nums}</style>";
          print "</head><body>";
          print "<h1>LAN Clients</h1>";
          printf "<p class=\"muted\">dnsmasq leases: <code>%s</code> • domain: <code>%s</code> • throughput: 30s rolling sample</p>\n", esc(leases_file), esc(domain);
          printf "<p><a href=\"https://%s/\">Home Assistant</a></p>\n", esc(ha_host);
          print "<table><thead><tr><th>Host</th><th>IP</th><th>MAC</th><th class=\"num\">Upload</th><th class=\"num\">Download</th><th>URL</th></tr></thead><tbody>";

          if (leaseCount == 0) {
            print "<tr><td colspan=\"6\" class=\"muted\">No lease file found or no active DHCP leases.</td></tr>";
          }

          for (i = 1; i <= leaseCount; i++) {
            ip = leaseIps[i];
            host = leaseHost[ip];
            mac = leaseMac[ip];
            fqdn = (host == "(unknown)") ? "" : host "." domain;
            url = (fqdn == "") ? "" : "http://" fqdn "/";

            printf "<tr>";
            printf "<td>%s</td>", esc(host);
            printf "<td><code>%s</code></td>", esc(ip);
            printf "<td><code>%s</code></td>", esc(mac);
            printf "<td class=\"num\">%s</td>", human_rate(rate(ip, "up"));
            printf "<td class=\"num\">%s</td>", human_rate(rate(ip, "down"));
            if (url == "") printf "<td class=\"muted\">—</td>";
            else printf "<td><a href=\"%s\">%s</a></td>", esc(url), esc(fqdn);
            printf "</tr>\n";
          }

          print "</tbody></table>";
          print "</body></html>";

          for (ip in ips) {
            printf "%s\t%d\t%d\t%d\n", ip, up[ip] + 0, down[ip] + 0, now > cur;
          }
        }
      ' "$up_tmp" "$down_tmp" "$prev" "$leases_input" >"$tmp"

    ${pkgs.coreutils}/bin/chmod 0644 "$tmp"
    ${pkgs.coreutils}/bin/mv "$tmp" "$out_dir/index.html"
    ${pkgs.coreutils}/bin/chmod 0644 "$cur"
    ${pkgs.coreutils}/bin/mv "$cur" "$prev"
  '';
in {
  options.homelab.lan-dashboard = {
    enable = lib.mkEnableOption "Simple LAN clients dashboard (reads dnsmasq leases)";

    port = lib.mkOption {
      type = lib.types.port;
      default = 8088;
      description = "TCP port to serve the dashboard on (LAN only).";
    };

    vhost = lib.mkOption {
      type = lib.types.str;
      default = "lan.${router.domain}";
      description = "DNS name for the dashboard.";
    };

    homeAssistantHost = lib.mkOption {
      type = lib.types.str;
      default = "home-assistant.${router.domain}";
      description = "DNS name for Home Assistant (used for a link on the dashboard).";
    };

    publish = {
      enable = lib.mkEnableOption "publish the LAN dashboard through homelab.services";

      host = lib.mkOption {
        type = lib.types.str;
        default = "dashboard.${router.domain}";
        description = "Hostname to register in homelab.services.";
      };

      access = lib.mkOption {
        type = lib.types.enum ["lan" "lan+vpn" "public"];
        default = "lan+vpn";
        description = "Access policy for the published dashboard service.";
      };
    };
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.publish.enable {
      homelab.services.enable = lib.mkDefault true;
      homelab.services.apps.${cfg.publish.host} = {
        access = cfg.publish.access;
        upstream = "http://${bindIp}:${toString cfg.port}";
        websockets = false;
      };
    })

    (lib.mkIf cfg.enable {
      services.nginx.enable = true;
      services.nginx.virtualHosts.${cfg.vhost} = {
        listen = [
          {
            addr = bindIp;
            port = cfg.port;
          }
        ];
        locations."/" = {
          root = stateDir;
          extraConfig = ''
            try_files $uri $uri/ /index.html =404;
          '';
        };
        extraConfig = ''
          access_log off;
        '';
      };

      systemd.services.homelab-lan-dashboard = {
        description = "Render LAN dashboard from dnsmasq leases and nftables traffic counters";
        serviceConfig = {
          Type = "oneshot";
          ExecStart = renderPage;
          User = "root";
          Group = "root";
          StateDirectory = "homelab-lan-dashboard";
          StateDirectoryMode = "0755";
          UMask = "0022";
        };
      };

      systemd.timers.homelab-lan-dashboard = {
        wantedBy = ["timers.target"];
        timerConfig = {
          OnBootSec = "15s";
          OnUnitActiveSec = "30s";
          Persistent = true;
        };
      };

      homelab.router.dns.aRecords = lib.mkIf config.homelab.core.network.router.dns.enable (lib.mkAfter [
        {
          name = cfg.vhost;
          address = bindIp;
        }
      ]);

      homelab.firewall.extraLanTcpPorts = lib.mkIf config.homelab.core.network.firewall.enable (lib.mkAfter [cfg.port]);

      # Generate the dashboard at least once during activation so the vhost
      # never starts with an empty directory (which yields 403 for `/`).
      system.activationScripts.homelab-lan-dashboard = ''
        if [ -x ${renderPage} ]; then
          ${renderPage} >/dev/null 2>&1 || true
        fi
      '';
    })
  ];
}
