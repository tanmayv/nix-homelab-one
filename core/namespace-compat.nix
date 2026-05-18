{config, lib, ...}: {
  imports = [
    (lib.mkAliasOptionModule ["homelab" "core" "network" "router"] ["homelab" "router"])
    (lib.mkAliasOptionModule ["homelab" "core" "network" "firewall"] ["homelab" "firewall"])
    (lib.mkAliasOptionModule ["homelab" "core" "network" "netns"] ["homelab" "netns"])
    (lib.mkAliasOptionModule ["homelab" "core" "network" "vpn" "wireguard"] ["homelab" "wireguard"])
    (lib.mkAliasOptionModule ["homelab" "core" "ingress" "lanProxy"] ["homelab" "lanHttpsProxy"])
    (lib.mkAliasOptionModule ["homelab" "core" "serviceRegistry"] ["homelab" "serviceRegistry"])
    (lib.mkAliasOptionModule ["homelab" "core" "publish"] ["homelab" "services"])
    (lib.mkAliasOptionModule ["homelab" "core" "secrets" "materialization"] ["homelab" "secrets"])
    (lib.mkAliasOptionModule ["homelab" "core" "secrets" "requests"] ["homelab" "aiSecrets" "requests"])
    (lib.mkAliasOptionModule ["homelab" "core" "controlPlane"] ["homelab" "controlPlane"])
    (lib.mkAliasOptionModule ["homelab" "core" "backups"] ["homelab" "backups"])
    (lib.mkAliasOptionModule ["homelab" "extension" "firewallRequests"] ["homelab" "aiFirewall"])
  ];

  options.homelab.core.secrets = {
    pending = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      readOnly = true;
      description = "Read-only alias of homelab.aiSecrets.pending.";
    };

    inventory = lib.mkOption {
      type = lib.types.attrsOf lib.types.anything;
      readOnly = true;
      description = "Read-only alias of homelab.aiSecrets.inventory.";
    };
  };

  config = {
    homelab.core.secrets.pending = config.homelab.aiSecrets.pending;
    homelab.core.secrets.inventory = config.homelab.aiSecrets.inventory;
  };
}
