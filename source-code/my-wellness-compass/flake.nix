{
  description = "My Wellness Compass — dev shell, packages, and home-manager module";

  inputs = {
    nixpkgs.url     = "github:NixOS/nixpkgs/nixpkgs-unstable";
    home-manager    = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, home-manager }:
    let
      systems      = [ "aarch64-darwin" "x86_64-darwin" "x86_64-linux" "aarch64-linux" ];
      forAllSystems = fn: nixpkgs.lib.genAttrs systems (system: fn nixpkgs.legacyPackages.${system});
    in {

      # ── Packages ─────────────────────────────────────────────────────────────
      #
      #   nix build .#frontend   →  static HTML/JS/CSS tree (serve with nginx/caddy)
      #   nix build .#server     →  wellness-server binary + bundled node_modules
      #   nix build              →  alias for .#server
      #
      # ⚠ First build: the npmDepsHash values below are placeholders.
      #   Run `nix build .#frontend 2>&1 | grep "got:"` (and same for .#server),
      #   then replace the sha256-AAA… strings with the values Nix prints.
      # ─────────────────────────────────────────────────────────────────────────

      packages = forAllSystems (pkgs: rec {

        # ── Frontend (Vite / React) ───────────────────────────────────────────
        frontend = pkgs.buildNpmPackage {
          pname   = "wellness-frontend";
          version = "0.0.0";

          src = pkgs.lib.cleanSourceWith {
            src    = ./.;
            filter = name: _type:
              let rel = pkgs.lib.removePrefix (toString ./. + "/") name;
              in !(pkgs.lib.hasPrefix "server/"     rel)
              && !(pkgs.lib.hasPrefix ".pgdata/"    rel)
              && !(pkgs.lib.hasPrefix "node_modules/" rel)
              && !(pkgs.lib.hasPrefix "dist/"       rel);
          };

          npmDepsHash = "sha256-dJ2DrzCKErr6+ISGCIp3GLDt6OWnKIN4ZErAb52amwA=";
          npmFlags    = [ "--legacy-peer-deps" ];

          installPhase = ''
            runHook preInstall
            cp -r dist $out
            runHook postInstall
          '';
        };

        # ── API Server (Express / TypeScript → compiled JS) ───────────────────
        server = pkgs.buildNpmPackage {
          pname   = "wellness-server";
          version = "0.0.0";
          src     = ./server;

          npmDepsHash     = "sha256-9C2tvEjEgIl0NHRsL1GSiHnTIHwB5YKhZGGdkIsQHvg=";
          nativeBuildInputs = [ pkgs.makeWrapper ];

          buildPhase = ''
            runHook preBuild
            npm run build          # tsc → dist/
            npm prune --omit=dev   # strip devDeps before we copy node_modules
            runHook postBuild
          '';

          installPhase = ''
            runHook preInstall
            mkdir -p $out/bin $out/lib $out/share/wellness-compass

            cp -r dist/.        $out/lib/
            cp -r node_modules  $out/lib/node_modules
            cp schema.sql       $out/share/wellness-compass/schema.sql

            # node's default resolution walks up from $out/lib, so
            # $out/lib/node_modules is picked up automatically — no NODE_PATH needed.
            makeWrapper ${pkgs.nodejs_22}/bin/node $out/bin/wellness-server \
              --add-flags "$out/lib/index.js"

            runHook postInstall
          '';
        };

        default = server;
      });

      # ── Dev shell ────────────────────────────────────────────────────────────
      #
      # `nix develop` — provides Node 22 + PostgreSQL 15.
      # Use this instead of system-installed node/postgres so that all agents
      # and contributors use the exact same versions.
      # ─────────────────────────────────────────────────────────────────────────

      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShell {
          packages = [ pkgs.nodejs_22 pkgs.postgresql_15 ];
          shellHook = ''
            echo "Node $(node --version) · psql $(psql --version | awk '{print $3}')"
            echo ""
            echo "  nix run            start everything (DB + API + frontend)"
            echo "  nix run .#db       start only PostgreSQL"
            echo "  nix run .#server   start only Express API (needs DB already up)"
            echo ""
          '';
        };
      });

      # ── Runnable apps (dev workflow) ─────────────────────────────────────────

      apps = forAllSystems (pkgs:
        let
          dbScript = pkgs.writeShellScript "wellness-db" ''
            set -e
            export PATH="${pkgs.postgresql_15}/bin:$PATH"

            PGDATA_DIR="$PWD/.pgdata"
            PGPORT=5432

            if [ ! -d "$PGDATA_DIR" ]; then
              echo "==> Initialising PostgreSQL cluster in .pgdata/ ..."
              initdb -D "$PGDATA_DIR" --no-locale --encoding=UTF8 --auth=trust 2>/dev/null
              cat >> "$PGDATA_DIR/postgresql.conf" <<EOF
listen_addresses = 'localhost'
port = $PGPORT
EOF
              echo "host all all 127.0.0.1/32 trust" >> "$PGDATA_DIR/pg_hba.conf"
            fi

            if pg_ctl -D "$PGDATA_DIR" status -q 2>/dev/null; then
              echo "==> PostgreSQL already running."
            else
              pg_ctl -D "$PGDATA_DIR" -l "$PGDATA_DIR/server.log" start -q
              until pg_isready -h localhost -p "$PGPORT" -q; do sleep 0.5; done
              echo "==> PostgreSQL started on port $PGPORT."
            fi

            if ! psql -h localhost -p "$PGPORT" -lqt 2>/dev/null | cut -d'|' -f1 | grep -qw wellness; then
              echo "==> Creating 'wellness' database and applying schema ..."
              createdb -h localhost -p "$PGPORT" wellness
              psql -h localhost -p "$PGPORT" -d wellness -f server/schema.sql -q
              echo "==> Schema applied."
            fi

            echo ""
            echo "  DATABASE_URL=postgres://localhost:$PGPORT/wellness"
            echo ""
            echo "  Press Ctrl-C to stop PostgreSQL."
            trap "pg_ctl -D '$PGDATA_DIR' stop -q && echo '==> PostgreSQL stopped.'" EXIT INT TERM
            tail -f "$PGDATA_DIR/server.log" &
            wait
          '';

          serverScript = pkgs.writeShellScript "wellness-server-dev" ''
            set -e
            export PATH="${pkgs.nodejs_22}/bin:$PATH"

            DATABASE_URL="''${DATABASE_URL:-postgres://localhost:5432/wellness}"
            API_PORT="''${PORT:-3001}"

            echo "==> Starting API server on :$API_PORT (DB: $DATABASE_URL)"
            cd "$(dirname "$0")/.."
            DATABASE_URL="$DATABASE_URL" PORT="$API_PORT" npx tsx server/index.ts
          '';

          devScript = pkgs.writeShellScript "wellness-dev" ''
            set -e
            export PATH="${pkgs.postgresql_15}/bin:${pkgs.nodejs_22}/bin:$PATH"

            PGDATA_DIR="$PWD/.pgdata"
            PGPORT=5432
            DB_NAME=wellness
            DATABASE_URL="postgres://localhost:$PGPORT/$DB_NAME"
            API_PORT=3001

            if [ ! -d "$PGDATA_DIR" ]; then
              echo "==> Initialising PostgreSQL cluster in .pgdata/ ..."
              initdb -D "$PGDATA_DIR" --no-locale --encoding=UTF8 --auth=trust 2>/dev/null
              cat >> "$PGDATA_DIR/postgresql.conf" <<EOF
listen_addresses = 'localhost'
port = $PGPORT
EOF
              echo "host all all 127.0.0.1/32 trust" >> "$PGDATA_DIR/pg_hba.conf"
            fi

            if ! pg_ctl -D "$PGDATA_DIR" status -q 2>/dev/null; then
              pg_ctl -D "$PGDATA_DIR" -l "$PGDATA_DIR/server.log" start -q
              until pg_isready -h localhost -p "$PGPORT" -q; do sleep 0.5; done
              echo "==> PostgreSQL started."
              STOP_PG=1
            fi

            if ! psql -h localhost -p "$PGPORT" -lqt 2>/dev/null | cut -d'|' -f1 | grep -qw "$DB_NAME"; then
              echo "==> Creating '$DB_NAME' database and applying schema ..."
              createdb -h localhost -p "$PGPORT" "$DB_NAME"
              psql -h localhost -p "$PGPORT" -d "$DB_NAME" -f server/schema.sql -q
            fi

            if [ ! -d node_modules ]; then
              echo "==> Installing npm dependencies ..."
              npm install --legacy-peer-deps --silent
            fi

            _stop() {
              echo ""
              echo "==> Stopping servers ..."
              kill "$API_PID" 2>/dev/null || true
              if [ -n "$STOP_PG" ]; then
                pg_ctl -D "$PGDATA_DIR" stop -q && echo "==> PostgreSQL stopped."
              fi
            }
            trap _stop EXIT INT TERM

            echo "==> Starting API server on :$API_PORT ..."
            DATABASE_URL="$DATABASE_URL" PORT="$API_PORT" npx tsx server/index.ts &
            API_PID=$!

            echo "==> Starting Vite on :8081 — http://localhost:8081"
            exec npm run dev
          '';
        in {
          default = { type = "app"; program = toString devScript; };
          db      = { type = "app"; program = toString dbScript; };
          server  = { type = "app"; program = toString serverScript; };
        }
      );

      # ── Home-manager module ───────────────────────────────────────────────────
      #
      # Wires up the API server as a user-level service (systemd on Linux,
      # launchd on macOS) via home-manager.  PostgreSQL must be running
      # separately — either via `nix run .#db` (dev) or a system service.
      #
      # Usage in your home.nix / flake:
      #
      #   inputs.wellness.url = "git+ssh://forgejo@git.mundus.in/tanmay/my-wellness-compass";
      #
      #   home-manager.users.you = { imports = [ inputs.wellness.homeManagerModules.default ]; }
      #
      #   services.wellness-compass = {
      #     enable      = true;
      #     databaseUrl = "postgres://localhost:5432/wellness";
      #   };
      # ─────────────────────────────────────────────────────────────────────────

      homeManagerModules.default = { config, lib, pkgs, ... }:
        let
          cfg = config.services.wellness-compass;
        in {
          options.services.wellness-compass = {

            enable = lib.mkEnableOption "Wellness Compass API server";

            package = lib.mkOption {
              type        = lib.types.package;
              default     = self.packages.${pkgs.system}.server;
              defaultText = lib.literalExpression "wellness.packages.\${system}.server";
              description = "The wellness-server package to run.";
            };

            port = lib.mkOption {
              type        = lib.types.port;
              default     = 3001;
              description = "TCP port the API server listens on.";
            };

            databaseUrl = lib.mkOption {
              type        = lib.types.str;
              default     = "postgres://localhost:5432/wellness";
              description = "PostgreSQL connection string.";
            };

            allowedOrigins = lib.mkOption {
              type        = lib.types.listOf lib.types.str;
              default     = [ "http://localhost:8081" "http://localhost:4173" ];
              description = "Origins allowed by the API CORS policy.";
            };

            extraEnv = lib.mkOption {
              type        = lib.types.attrsOf lib.types.str;
              default     = {};
              description = "Additional environment variables passed to the server process.";
              example     = lib.literalExpression ''{ NODE_ENV = "production"; }'';
            };
          };

          config = lib.mkIf cfg.enable {

            # Make the binary available in PATH
            home.packages = [ cfg.package ];

            # ── Linux: systemd user service ─────────────────────────────────
            systemd.user.services.wellness-server = lib.mkIf pkgs.stdenv.isLinux {
              Unit = {
                Description = "Wellness Compass API Server";
                After       = [ "network.target" ];
              };
              Service = {
                ExecStart   = "${cfg.package}/bin/wellness-server";
                Restart     = "on-failure";
                RestartSec  = "5s";
                Environment = lib.mapAttrsToList (k: v: "${k}=${v}") (
                  {
                    DATABASE_URL    = cfg.databaseUrl;
                    PORT            = toString cfg.port;
                    ALLOWED_ORIGINS = lib.concatStringsSep "," cfg.allowedOrigins;
                    NODE_ENV        = "production";
                  } // cfg.extraEnv
                );
              };
              Install.WantedBy = [ "default.target" ];
            };

            # ── macOS: launchd user agent ────────────────────────────────────
            launchd.agents.wellness-server = lib.mkIf pkgs.stdenv.isDarwin {
              enable = true;
              config = {
                Label           = "wellness-server";
                ProgramArguments = [ "${cfg.package}/bin/wellness-server" ];
                EnvironmentVariables = {
                  DATABASE_URL    = cfg.databaseUrl;
                  PORT            = toString cfg.port;
                  ALLOWED_ORIGINS = lib.concatStringsSep "," cfg.allowedOrigins;
                  NODE_ENV        = "production";
                } // cfg.extraEnv;
                RunAtLoad  = true;
                KeepAlive  = true;
                StandardOutPath = "${config.home.homeDirectory}/.local/log/wellness-server.log";
                StandardErrorPath = "${config.home.homeDirectory}/.local/log/wellness-server.log";
              };
            };
          };
        };
    };
}
