{ pkgs, nixosConfig }:
let
  cfg = nixosConfig;
  authelia = cfg.homelab.core.services.authelia;
  service = cfg.services.authelia.instances."";
  publish = cfg.homelab.services.services."auth.mundus.in";
  secrets = cfg.homelab.core.secrets.requests;
  pg = cfg.homelab.core.data.databases.postgresql;
  backup = cfg.homelab.backups.items.authelia;
  unit = cfg.systemd.services.authelia;
  renderUnit = cfg.systemd.services.authelia-users-database;
  hasRole = name: builtins.any (r: r.name == name) pg.roles;
  hasDb = name: owner: builtins.any (d: d.name == name && d.owner == owner) pg.databases;
  hasPublic = host: builtins.elem host cfg.homelab.services.publicHosts;
  assertMsg = cond: msg: if cond then "" else builtins.throw msg;
in
pkgs.runCommand "authelia-core-public-edge-eval" {} ''
  ${assertMsg authelia.enable "homelab.core.services.authelia must be enabled"}
  ${assertMsg service.enable "services.authelia default instance must be enabled"}
  ${assertMsg (service.settings.server.address == "tcp://127.0.0.1:9093/") "Authelia must bind localhost:9093"}
  ${assertMsg (publish.access == "public") "auth.mundus.in must be public for VPS prototype"}
  ${assertMsg (publish.upstream == "http://127.0.0.1:9093") "auth.mundus.in upstream mismatch"}
  ${assertMsg publish.websockets "auth.mundus.in websockets should be enabled"}
  ${assertMsg (hasPublic "auth.mundus.in") "auth.mundus.in missing from public hosts"}
  ${assertMsg (hasRole "authelia") "Authelia PostgreSQL role missing"}
  ${assertMsg (hasDb "authelia" "authelia") "Authelia PostgreSQL database missing"}
  ${assertMsg (service.settings.authentication_backend.file.path == "/run/authelia/users_database.yml") "Authelia rendered users DB path mismatch"}
  ${assertMsg (builtins.elem "postgresql.service" (unit.after or [])) "authelia.service should order after PostgreSQL"}
  ${assertMsg (builtins.elem "authelia-users-database.service" (unit.requires or [])) "authelia.service should require users DB renderer"}
  ${assertMsg (renderUnit.serviceConfig.Type == "oneshot") "users DB renderer should be oneshot"}
  ${assertMsg (secrets."authelia-jwt-secret".restartUnits == ["authelia.service"]) "JWT secret restartUnits mismatch"}
  ${assertMsg (secrets."authelia-storage-encryption-key".restartUnits == ["authelia.service"]) "storage secret restartUnits mismatch"}
  ${assertMsg (secrets."authelia-user-name".restartUnits == ["authelia-users-database.service" "authelia.service"]) "user name secret restartUnits mismatch"}
  ${assertMsg (secrets."authelia-user-display-name".restartUnits == ["authelia-users-database.service" "authelia.service"]) "display name secret restartUnits mismatch"}
  ${assertMsg (secrets."authelia-user-email".restartUnits == ["authelia-users-database.service" "authelia.service"]) "email secret restartUnits mismatch"}
  ${assertMsg (secrets."authelia-user-password-hash".restartUnits == ["authelia-users-database.service" "authelia.service"]) "password hash secret restartUnits mismatch"}
  ${assertMsg (builtins.elem "postgresql.service" backup.services) "Authelia backup should mention PostgreSQL"}
  ${assertMsg (builtins.elem "authelia-user-password-hash" backup.requiredSecrets) "Authelia backup should require password hash secret"}
  ${assertMsg cfg.homelab.backups.postgresql.enable "PostgreSQL backups should be enabled"}
  touch $out
''
