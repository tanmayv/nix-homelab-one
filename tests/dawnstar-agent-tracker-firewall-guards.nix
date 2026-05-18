{
  pkgs,
  nixosConfig,
}: let
  dataFile = pkgs.writeText "dawnstar-agent-tracker-firewall-guards.json" (builtins.toJSON {
    env = nixosConfig.home-manager.users.tanmay.systemd.user.services.agent-tracker.Service.Environment;
    aiLan = nixosConfig.homelab.aiFirewall.lanTcpPorts;
    aiVpn = nixosConfig.homelab.aiFirewall.vpnTcpPorts;
    fwLan = nixosConfig.homelab.firewall.extraLanTcpPorts;
    fwVpn = nixosConfig.homelab.firewall.extraVpnTcpPorts;
    fwUpstream = nixosConfig.homelab.firewall.extraUpstreamTcpPorts;
  });
in
  pkgs.runCommand "dawnstar-agent-tracker-firewall-guards" {} ''
    ${pkgs.python3}/bin/python3 - <<'PY'
import json
from pathlib import Path

data = json.loads(Path('${dataFile}').read_text())
env = data["env"]
assert "AGENT_REGISTRY_URL=https://agents.mundus.in" in env, env
assert "AGENT_TRACKER_HTTP_PORT=19876" in env, env
assert not any(v.startswith("AGENT_TRACKER_ADDRESS=") for v in env), env
for key in ("aiLan", "aiVpn", "fwLan", "fwVpn", "fwUpstream"):
    assert 19876 not in data[key], (key, data[key])
PY
    touch $out
  ''
