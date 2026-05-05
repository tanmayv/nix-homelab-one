{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.homelab.netns;
  router = config.homelab.router;
  lanIp = lib.head (lib.splitString "/" router.lanAddress);
  nsIp = lib.head (lib.splitString "/" cfg.address);
  nsPath = "/run/netns/${cfg.name}";
in {
  options.homelab.netns = {
    enable = lib.mkEnableOption "Run selected homelab services in a LAN-only network namespace";

    name = lib.mkOption {
      type = lib.types.str;
      default = "homelab";
      description = "Network namespace name (creates /run/netns/<name>).";
    };

    address = lib.mkOption {
      type = lib.types.str;
      default = "10.27.0.2/24";
      description = "Static IPv4 address (CIDR) for the namespace interface.";
    };

    gateway = lib.mkOption {
      type = lib.types.str;
      default = lanIp;
      description = "Default IPv4 gateway inside the namespace (usually the router LAN IP).";
    };

    bridge = lib.mkOption {
      type = lib.types.str;
      default = router.lanBridge;
      description = "Bridge to attach the host-side veth to (usually homelab.router.lanBridge).";
    };

    hostVeth = lib.mkOption {
      type = lib.types.str;
      default = "veth-${cfg.name}";
      description = "Host-side veth interface name.";
    };

    nsVeth = lib.mkOption {
      type = lib.types.str;
      default = "eth0";
      description = "Namespace-side veth interface name.";
    };

    ip = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      default = nsIp;
      description = "Derived IPv4 address (no CIDR) for convenience.";
    };

    runHomeAssistant = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Move the Home Assistant systemd unit into the namespace.";
    };

    runMqtt = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Move the Mosquitto systemd unit into the namespace.";
    };

    runNginx = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Move the nginx systemd unit into the namespace.";
    };

    runPostgresql = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Move the PostgreSQL systemd unit into the namespace.";
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.services = let
      netnsService = {
        homelab-netns = {
          description = "Homelab network namespace (${cfg.name}) attached to LAN bridge";
          wantedBy = ["multi-user.target"];
          after = [
            "network.target"
            "systemd-networkd.service"
          ];
          requires = ["systemd-networkd.service"];
          before =
            lib.optionals (cfg.runHomeAssistant && config.services.home-assistant.enable) ["home-assistant.service"]
            ++ lib.optionals (cfg.runMqtt && config.services.mosquitto.enable) ["mosquitto.service"]
            ++ lib.optionals (cfg.runNginx && config.services.nginx.enable) ["nginx.service"]
            ++ lib.optionals (cfg.runPostgresql && config.services.postgresql.enable) ["postgresql.service"];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
          };
          path = [
            pkgs.iproute2
            pkgs.coreutils
            pkgs.gnugrep
          ];
          script = ''
            set -euo pipefail

            ns=${lib.escapeShellArg cfg.name}
            br=${lib.escapeShellArg cfg.bridge}
            host_if=${lib.escapeShellArg cfg.hostVeth}
            ns_if=${lib.escapeShellArg cfg.nsVeth}
            addr=${lib.escapeShellArg cfg.address}
            gw=${lib.escapeShellArg cfg.gateway}

            # Ensure the bridge exists and is up before attaching the veth.
            # FIXME: Remove this busy-wait once we have reliable ordering guarantees
            # (i.e., homelab-netns can only start after the bridge is created by networkd).
            for _ in $(seq 1 50); do
              if ip link show "$br" >/dev/null 2>&1; then
                break
              fi
              sleep 0.1
            done
            ip link show "$br" >/dev/null 2>&1
            ip link set "$br" up || true

            if ! ip netns list | ${pkgs.gnugrep}/bin/grep -qE "^''${ns}[[:space:]]"; then
              ip netns add "$ns"
            fi

            if ip link show "$host_if" >/dev/null 2>&1; then
              ip link del "$host_if"
            fi

            ip link add "$host_if" type veth peer name "$ns_if"
            ip link set "$ns_if" netns "$ns"

            ip link set "$host_if" master "$br"
            ip link set "$host_if" up

            ip -n "$ns" link set lo up
            ip -n "$ns" addr flush dev "$ns_if" || true
            ip -n "$ns" addr add "$addr" dev "$ns_if"
            ip -n "$ns" link set "$ns_if" up
            ip -n "$ns" route replace default via "$gw"
          '';
          postStop = ''
            set -euo pipefail

            ns=${lib.escapeShellArg cfg.name}
            host_if=${lib.escapeShellArg cfg.hostVeth}

            if ip link show "$host_if" >/dev/null 2>&1; then
              ip link del "$host_if"
            fi

            if ip netns list | ${pkgs.gnugrep}/bin/grep -qE "^''${ns}[[:space:]]"; then
              ip netns del "$ns"
            fi
          '';
        };
      };

      inNs = serviceName: {
        "${serviceName}" = {
          after = ["homelab-netns.service"];
          requires = ["homelab-netns.service"];
          serviceConfig.NetworkNamespacePath = nsPath;
        };
      };
    in
      lib.mkMerge [
        netnsService
        (lib.mkIf (cfg.runHomeAssistant && config.services.home-assistant.enable) (inNs "home-assistant"))
        (lib.mkIf (cfg.runMqtt && config.services.mosquitto.enable) (inNs "mosquitto"))
        (lib.mkIf (cfg.runNginx && config.services.nginx.enable) (inNs "nginx"))
        (lib.mkIf (cfg.runPostgresql && config.services.postgresql.enable) (inNs "postgresql"))
      ];
  };
}
