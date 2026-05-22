{
  pkgs,
  nixosConfig,
}: let
  dataFile = pkgs.writeText "dawnstar-agent-tracker-firewall-guards.json" (builtins.toJSON {
    env = nixosConfig.home-manager.users.tanmay.systemd.user.services.agent-tracker.Service.Environment;
    aiLan = nixosConfig.homelab.extension.firewallRequests.lanTcpPorts;
    aiVpn = nixosConfig.homelab.extension.firewallRequests.vpnTcpPorts;
    fwLan = nixosConfig.homelab.core.network.firewall.extraLanTcpPorts;
    fwVpn = nixosConfig.homelab.core.network.firewall.extraVpnTcpPorts;
    fwUpstream = nixosConfig.homelab.core.network.firewall.extraUpstreamTcpPorts;
    agentRegistryApp = nixosConfig.homelab.services.apps."agents.mundus.in";
    publicHosts = nixosConfig.homelab.services.publicHosts;
    lanVpnHosts = nixosConfig.homelab.services.lanVpnHosts;
  });
in
  pkgs.runCommand "dawnstar-agent-tracker-firewall-guards" {} ''
    ${pkgs.python3}/bin/python3 - <<'PY'
import json
from pathlib import Path

data = json.loads(Path('${dataFile}').read_text())
env = data["env"]
registry_values = []
for entry in env:
    normalized = entry
    if normalized.startswith('"') and normalized.endswith('"'):
        normalized = normalized[1:-1].replace('\\"', '"').replace('\\\\', '\\')
    if normalized.startswith("AGENT_REGISTRIES_JSON="):
        registry_values.append(normalized.removeprefix("AGENT_REGISTRIES_JSON="))
assert registry_values, env
registries = json.loads(registry_values[-1])
assert registries == [{"name": "default", "token-file": None, "url": "https://agents.mundus.in"}], registries
assert not any(v.startswith("AGENT_REGISTRY_URL=") for v in env), env
assert "AGENT_TRACKER_HTTP_PORT=19876" in env, env
assert "TMUX_TMPDIR=/run/user/1000" in env, env
assert not any(v.startswith("AGENT_TRACKER_ADDRESS=") for v in env), env
assert data["agentRegistryApp"]["access"] == "lan+vpn", data["agentRegistryApp"]
assert "agents.mundus.in" not in data["publicHosts"], data["publicHosts"]
assert "agents.mundus.in" in data["lanVpnHosts"], data["lanVpnHosts"]
for key in ("aiLan", "aiVpn", "fwLan", "fwVpn", "fwUpstream"):
    assert 19876 not in data[key], (key, data[key])
PY
    touch $out
  ''
