{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.homelab.core.services.authelia;
  baseUrl = "https://${cfg.host}";
in {
  options.homelab.authelia = {
    enable = lib.mkEnableOption "Authelia core auth portal";

    host = lib.mkOption {
      type = lib.types.str;
      default = "auth.mundus.in";
      description = "Hostname for the Authelia portal.";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 9093;
      description = "Local TCP port for Authelia.";
    };

    publish = {
      access = lib.mkOption {
        type = lib.types.enum ["lan" "lan+vpn" "public"];
        default = "public";
        description = "Access policy for the Authelia portal publication.";
      };
    };

    database = {
      name = lib.mkOption {
        type = lib.types.str;
        default = "authelia";
        description = "PostgreSQL database name for Authelia.";
      };

      owner = lib.mkOption {
        type = lib.types.str;
        default = "authelia";
        description = "PostgreSQL role/user for Authelia.";
      };
    };

    secrets = {
      jwtSecretFile = lib.mkOption {
        type = lib.types.str;
        default = "/run/secrets/authelia-jwt-secret";
        description = "Runtime path for Authelia JWT secret.";
      };

      storageEncryptionKeyFile = lib.mkOption {
        type = lib.types.str;
        default = "/run/secrets/authelia-storage-encryption-key";
        description = "Runtime path for Authelia storage encryption key.";
      };

      userNameFile = lib.mkOption {
        type = lib.types.str;
        default = "/run/secrets/authelia-user-name";
        description = "Runtime path containing the initial Authelia username.";
      };

      userDisplayNameFile = lib.mkOption {
        type = lib.types.str;
        default = "/run/secrets/authelia-user-display-name";
        description = "Runtime path containing the initial Authelia user's display name.";
      };

      userEmailFile = lib.mkOption {
        type = lib.types.str;
        default = "/run/secrets/authelia-user-email";
        description = "Runtime path containing the initial Authelia user's email address.";
      };

      userPasswordHashFile = lib.mkOption {
        type = lib.types.str;
        default = "/run/secrets/authelia-user-password-hash";
        description = "Runtime path containing the initial Authelia user's Argon2id password hash.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    homelab.core.data.databases.postgresql = {
      enable = true;
      roles = [{name = cfg.database.owner;}];
      databases = [{name = cfg.database.name; owner = cfg.database.owner;}];
    };

    homelab.services.enable = lib.mkDefault true;
    homelab.services.services.${cfg.host} = {
      access = cfg.publish.access;
      upstream = "http://127.0.0.1:${toString cfg.port}";
      websockets = true;
    };

    services.authelia.instances."" = {
      enable = true;
      user = "authelia";
      group = "authelia";

      secrets = {
        jwtSecretFile = cfg.secrets.jwtSecretFile;
        storageEncryptionKeyFile = cfg.secrets.storageEncryptionKeyFile;
      };

      settings = {
        theme = "auto";
        default_2fa_method = "";

        server.address = "tcp://127.0.0.1:${toString cfg.port}/";

        log = {
          level = "info";
          format = "json";
        };

        authentication_backend.file = {
          path = "/run/authelia/users_database.yml";
          watch = false;
        };

        access_control = {
          default_policy = "one_factor";
          rules = [
            {
              domain = cfg.host;
              policy = "one_factor";
            }
          ];
        };

        session = {
          cookies = [
            {
              domain = "mundus.in";
              authelia_url = baseUrl;
            }
          ];
        };

        storage.postgres = {
          address = "unix:///run/postgresql/.s.PGSQL.5432";
          database = cfg.database.name;
          username = cfg.database.owner;
        };

        notifier.filesystem.filename = "/var/lib/authelia/notification.txt";
      };
    };

    systemd.services.authelia-users-database = {
      description = "Render Authelia file-authentication users database";
      before = ["authelia.service"];
      requiredBy = ["authelia.service"];
      unitConfig.ConditionPathExists = [
        cfg.secrets.userNameFile
        cfg.secrets.userDisplayNameFile
        cfg.secrets.userEmailFile
        cfg.secrets.userPasswordHashFile
      ];
      serviceConfig = {
        Type = "oneshot";
        User = "root";
        Group = "authelia";
        RuntimeDirectory = "authelia";
        RuntimeDirectoryMode = "0750";
        RuntimeDirectoryPreserve = "yes";
      };
      script = ''
        ${pkgs.python3}/bin/python3 ${pkgs.writeText "render-authelia-users.py" ''
          from pathlib import Path

          def read(path):
              return Path(path).read_text().strip()

          def sq(value):
              quote = chr(39)
              return quote + value.replace(quote, quote + quote) + quote

          username = read(${builtins.toJSON cfg.secrets.userNameFile})
          display_name = read(${builtins.toJSON cfg.secrets.userDisplayNameFile})
          email = read(${builtins.toJSON cfg.secrets.userEmailFile})
          password_hash = read(${builtins.toJSON cfg.secrets.userPasswordHashFile})

          if not username or any(ch in username for ch in ':\n\r\t '):
              raise SystemExit('Authelia username must be non-empty and must not contain whitespace, colon, or newlines')
          if not password_hash.startswith('$argon2'):
              raise SystemExit('Authelia password hash must look like an Argon2 hash')

          out = Path('/run/authelia/users_database.yml')
          out.write_text(
              'users:\n'
              f'  {username}:\n'
              f'    displayname: {sq(display_name)}\n'
              f'    password: {sq(password_hash)}\n'
              f'    email: {sq(email)}\n'
              '    groups:\n'
              '      - admins\n'
          )
          out.chmod(0o440)
        ''}
        chown authelia:authelia /run/authelia/users_database.yml
      '';
    };

    systemd.services.authelia = {
      after = ["postgresql.service" "authelia-users-database.service"];
      wants = ["postgresql.service"];
      requires = ["authelia-users-database.service"];
      unitConfig.ConditionPathExists = [
        cfg.secrets.jwtSecretFile
        cfg.secrets.storageEncryptionKeyFile
        "/run/authelia/users_database.yml"
      ];
    };

    homelab.backups.items.authelia = {
      label = "Authelia auth state";
      paths = ["/var/lib/authelia"];
      services = ["authelia.service" "postgresql.service"];
      requiredSecrets = [
        "authelia-jwt-secret"
        "authelia-storage-encryption-key"
        "authelia-user-name"
        "authelia-user-display-name"
        "authelia-user-email"
        "authelia-user-password-hash"
      ];
      recoveryNotes = [
        "Restore PostgreSQL database `authelia` from the PostgreSQL dump before starting authelia.service."
        "Restore Authelia runtime secrets and users database."
      ];
    };
  };
}
