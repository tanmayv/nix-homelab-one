{
  pkgs,
  nixosConfig,
}: let
  dataFile = pkgs.writeText "dawnstar-nfc-canary-host-prep.json" (builtins.toJSON {
    instanceId = nixosConfig.homelab.extensionsPrototype.instanceId;
    proxyEnabled = nixosConfig.homelab.services.integrations.proxy.enable;
    app = nixosConfig.homelab.services.apps."nfc-player-canary.mundus.in";
    secret = nixosConfig.homelab.aiSecrets.requests."nfc-music-proxy-canary-token";
    aiLan = nixosConfig.homelab.aiFirewall.lanTcpPorts;
    aiVpn = nixosConfig.homelab.aiFirewall.vpnTcpPorts;
    fwLan = nixosConfig.homelab.firewall.extraLanTcpPorts;
    fwVpn = nixosConfig.homelab.firewall.extraVpnTcpPorts;
    fwUpstream = nixosConfig.homelab.firewall.extraUpstreamTcpPorts;
  });
in
  pkgs.runCommand "dawnstar-nfc-canary-host-prep" {} ''
    ${pkgs.python3}/bin/python3 - <<'PY'
import json
from pathlib import Path

data = json.loads(Path('${dataFile}').read_text())
assert data["instanceId"] == "nfc-music-proxy-canary", data
assert data["proxyEnabled"] is True, data
assert data["app"]["upstream"] == "http://127.0.0.1:18090", data
assert data["app"]["access"] == "lan", data
secret = data["secret"]
assert secret["app"] == "nfc-music-proxy", secret
assert secret["key"] == "proxy_token", secret
assert secret["path"] == "/run/secrets/nfc-music-proxy-canary-token", secret
assert secret["description"] == "canary runtime alias for the existing nfc proxy token", secret
assert secret["requestedBy"] == "nfc-music-proxy-canary", secret
assert secret["restartUnits"] == ["extension-nfc-music-proxy-canary-app.service"], secret
for key in ("aiLan", "aiVpn", "fwLan", "fwVpn", "fwUpstream"):
    assert 18090 not in data[key], (key, data[key])
PY
    touch $out
  ''
