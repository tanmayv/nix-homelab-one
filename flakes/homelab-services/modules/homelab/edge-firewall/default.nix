{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.homelab.edgeFirewall;

  cloudflareTcpPorts = cfg.cloudflareOnlyTcpPorts;
  extraTcpPorts =
    builtins.filter (p: !(builtins.elem p cloudflareTcpPorts)) cfg.extraAllowedTcpPorts;
in {
  options.homelab.edgeFirewall = {
    enable = lib.mkEnableOption "nftables firewall for internet-exposed hosts";

    allowIcmp = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Allow ICMP (e.g. ping).";
    };

    allowSsh = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Allow SSH (22/tcp).";
    };

    sshAllowedCidrs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = ["0.0.0.0/0"];
      description = "CIDRs allowed to reach SSH (only applies when allowSsh = true).";
      example = ["203.0.113.10/32"];
    };

    extraAllowedTcpPorts = lib.mkOption {
      type = lib.types.listOf lib.types.port;
      default = [];
      description = "Additional TCP ports to allow from the internet.";
    };

    cloudflareOnlyTcpPorts = lib.mkOption {
      type = lib.types.listOf lib.types.port;
      default = [];
      description = ''
        TCP ports that should only be reachable from Cloudflare IP ranges (when Cloudflare proxy is enabled).

        This creates nftables sets `cloudflare_ipv4`/`cloudflare_ipv6` and a timer that keeps them up to date
        by fetching Cloudflare's published IP lists.
      '';
      example = [
        80
        443
      ];
    };

    cloudflareIpsUpdateInterval = lib.mkOption {
      type = lib.types.str;
      default = "12h";
      description = "How often to refresh Cloudflare IP ranges when cloudflareOnlyTcpPorts is non-empty.";
      example = "6h";
    };

    extraAllowedUdpPorts = lib.mkOption {
      type = lib.types.listOf lib.types.port;
      default = [];
      description = "Additional UDP ports to allow from the internet.";
    };
  };

  config = lib.mkIf cfg.enable {
    networking.firewall.enable = lib.mkDefault false;
    networking.nftables.enable = true;

    networking.nftables.ruleset = let
      cloudflarePortsRule = lib.optionalString (cloudflareTcpPorts != []) ''
        tcp dport { ${lib.concatMapStringsSep ", " toString cloudflareTcpPorts} } ip saddr @cloudflare_ipv4 accept
        tcp dport { ${lib.concatMapStringsSep ", " toString cloudflareTcpPorts} } ip6 saddr @cloudflare_ipv6 accept
      '';
      sshRule = lib.optionalString cfg.allowSsh ''
        ip saddr { ${lib.concatStringsSep ", " cfg.sshAllowedCidrs} } tcp dport 22 accept
      '';
      icmpRule = lib.optionalString cfg.allowIcmp ''
        ip protocol icmp accept
      '';
      extraTcpRule = lib.optionalString (extraTcpPorts != []) ''
        tcp dport { ${lib.concatMapStringsSep ", " toString extraTcpPorts} } accept
      '';
      extraUdpRule = lib.optionalString (cfg.extraAllowedUdpPorts != []) ''
        udp dport { ${lib.concatMapStringsSep ", " toString cfg.extraAllowedUdpPorts} } accept
      '';
    in ''
      table inet filter {
        ${lib.optionalString (cloudflareTcpPorts != []) ''
        set cloudflare_ipv4 {
          type ipv4_addr
          flags interval
        }

        set cloudflare_ipv6 {
          type ipv6_addr
          flags interval
        }
      ''}

        chain input {
          type filter hook input priority 0; policy drop;

          iifname "lo" accept
          ct state established,related accept

          ${icmpRule}

          ${sshRule}

          ${cloudflarePortsRule}

          ${extraTcpRule}
          ${extraUdpRule}
        }
      }
    '';

    systemd.services.cloudflare-ips-update = lib.mkIf (cloudflareTcpPorts != []) {
      description = "Update nftables sets for Cloudflare IP allowlist (edge firewall)";
      wants = ["network-online.target"];
      after = [
        "network-online.target"
        "nftables.service"
      ];
      serviceConfig = {
        Type = "oneshot";
        StateDirectory = "cloudflare-ips";
        WorkingDirectory = "/var/lib/cloudflare-ips";
      };
      path = [
        pkgs.curl
        pkgs.nftables
        pkgs.coreutils
        pkgs.gnugrep
      ];
      script = ''
        set -euo pipefail
        export LC_ALL=C

        v4_url="https://www.cloudflare.com/ips-v4"
        v6_url="https://www.cloudflare.com/ips-v6"

        echo "cloudflare-ips-update: fetching Cloudflare IP ranges" >&2
        echo "cloudflare-ips-update: v4_url=$v4_url" >&2
        echo "cloudflare-ips-update: v6_url=$v6_url" >&2

        raw_v4="$(mktemp)"
        raw_v6="$(mktemp)"
        tmp_v4="$(mktemp)"
        tmp_v6="$(mktemp)"
        trap 'rm -f "$raw_v4" "$raw_v6" "$tmp_v4" "$tmp_v6" /run/cloudflare-ips.nft' EXIT

        curl -fsS --retry 3 --retry-delay 1 "$v4_url" -o "$raw_v4"
        curl -fsS --retry 3 --retry-delay 1 "$v6_url" -o "$raw_v6"

        echo "cloudflare-ips-update: fetched bytes v4=$(${pkgs.coreutils}/bin/wc -c <"$raw_v4") v6=$(${pkgs.coreutils}/bin/wc -c <"$raw_v6")" >&2

        # Normalize + extract only valid CIDR lines. This is more robust than
        # rejecting the whole file due to a single unexpected line (HTML, etc).
        ${pkgs.coreutils}/bin/tr -d '\r' <"$raw_v4" \
          | ${pkgs.gnugrep}/bin/grep -E '^[0-9]+[.][0-9]+[.][0-9]+[.][0-9]+/[0-9]+$' \
          >"$tmp_v4" || true
        ${pkgs.coreutils}/bin/tr -d '\r' <"$raw_v6" \
          | ${pkgs.gnugrep}/bin/grep -E '^[0-9a-fA-F:]+/[0-9]+$' \
          >"$tmp_v6" || true

        v4_count="$(${pkgs.coreutils}/bin/wc -l <"$tmp_v4" | ${pkgs.coreutils}/bin/tr -d ' ')"
        v6_count="$(${pkgs.coreutils}/bin/wc -l <"$tmp_v6" | ${pkgs.coreutils}/bin/tr -d ' ')"
        echo "cloudflare-ips-update: parsed CIDRs v4=$v4_count v6=$v6_count" >&2

        # Sanity check: we should have at least one CIDR in each file.
        if [ ! -s "$tmp_v4" ]; then
          echo "Cloudflare IPv4 list sanity check failed (no valid CIDRs parsed)" >&2
          echo "First 10 lines of fetched IPv4 content:" >&2
          ${pkgs.coreutils}/bin/head -n 10 "$raw_v4" | ${pkgs.coreutils}/bin/cat -A >&2 || true
          exit 1
        fi
        if [ ! -s "$tmp_v6" ]; then
          echo "Cloudflare IPv6 list sanity check failed (no valid CIDRs parsed)" >&2
          echo "First 10 lines of fetched IPv6 content:" >&2
          ${pkgs.coreutils}/bin/head -n 10 "$raw_v6" | ${pkgs.coreutils}/bin/cat -A >&2 || true
          exit 1
        fi

        echo "cloudflare-ips-update: sample v4:" >&2
        ${pkgs.coreutils}/bin/head -n 5 "$tmp_v4" | ${pkgs.coreutils}/bin/cat -A >&2 || true
        echo "cloudflare-ips-update: sample v6:" >&2
        ${pkgs.coreutils}/bin/head -n 5 "$tmp_v6" | ${pkgs.coreutils}/bin/cat -A >&2 || true

        elements_v4="$(paste -sd, - < "$tmp_v4")"
        elements_v6="$(paste -sd, - < "$tmp_v6")"

        cat > /run/cloudflare-ips.nft <<EOF
        flush set inet filter cloudflare_ipv4
        flush set inet filter cloudflare_ipv6
        add element inet filter cloudflare_ipv4 { $elements_v4 }
        add element inet filter cloudflare_ipv6 { $elements_v6 }
        EOF

        if ! nft -f /run/cloudflare-ips.nft; then
          echo "cloudflare-ips-update: nft load failed; showing first 80 lines of generated rules:" >&2
          ${pkgs.coreutils}/bin/nl -ba /run/cloudflare-ips.nft | ${pkgs.coreutils}/bin/head -n 80 >&2 || true
          echo "cloudflare-ips-update: nftables table state:" >&2
          nft list table inet filter >&2 || true
          exit 1
        fi

        echo "cloudflare-ips-update: nft sets updated successfully" >&2
      '';
    };

    systemd.timers.cloudflare-ips-update = lib.mkIf (cloudflareTcpPorts != []) {
      description = "Periodic Cloudflare IP allowlist refresh (edge firewall)";
      wantedBy = ["timers.target"];
      timerConfig = {
        OnBootSec = "2m";
        OnUnitActiveSec = cfg.cloudflareIpsUpdateInterval;
        RandomizedDelaySec = "10m";
        Persistent = true;
      };
    };

    system.activationScripts.cloudflare-ips-update = lib.mkIf (cloudflareTcpPorts != []) ''
      if [ -x /run/current-system/sw/bin/systemctl ]; then
        /run/current-system/sw/bin/systemctl start cloudflare-ips-update.service >/dev/null 2>&1 || true
      fi
    '';
  };
}
