# My Wellness Compass

A personal wellness dashboard for a single user. Tracks menstrual cycle phase, nutrition, water, sleep, energy, skincare, supplements, and daily habits — with an AI coach tab backed by Gemini.

## Stack

| Layer | Technology |
|---|---|
| Frontend | React 19 + TypeScript, Vite, Tailwind CSS, shadcn/ui |
| API | Express 4, TypeScript (compiled via `tsc`) |
| Database | PostgreSQL 15 (local cluster managed by the Nix dev shell) |
| Dev env | Nix flake — Node 22 + PostgreSQL 15, pinned |
| Deployment | `nix build` packages + home-manager module |

## Development

Requires [Nix](https://nixos.org/download) with flakes enabled. Do not use system-installed Node or PostgreSQL.

```bash
# Enter the dev shell (Node 22 + PostgreSQL 15 in PATH)
nix develop

# Start everything: PostgreSQL + Express API + Vite
nix run

# Or start services individually
nix run .#db       # PostgreSQL on :5432, cluster in .pgdata/
nix run .#server   # Express API on :3001 (needs DB already running)
```

- Frontend: **http://localhost:8081**
- API: **http://localhost:3001**

First run initialises the database cluster in `.pgdata/` and applies `server/schema.sql` automatically.

## Building for deployment

```bash
nix build .#frontend   # static SPA → ./result/ (serve with nginx/caddy)
nix build .#server     # Node binary → ./result/bin/wellness-server
```

**First build only:** the `npmDepsHash` fields in `flake.nix` are placeholders. Run each build, read the `got: sha256-XXX=` line from the error, and paste the value into the matching field.

## Deploying with home-manager

The flake exposes a `homeManagerModules.default` module that runs the API server as a user service (systemd on Linux, launchd on macOS).

```nix
# your system flake.nix
inputs.wellness.url = "git+ssh://forgejo@git.mundus.in/tanmay/my-wellness-compass";
```

```nix
# home.nix
imports = [ inputs.wellness.homeManagerModules.default ];

services.wellness-compass = {
  enable         = true;
  databaseUrl    = "postgres://localhost:5432/wellness";
  allowedOrigins = [ "https://wellness.example.com" ];
};
```

PostgreSQL and a reverse proxy (nginx/caddy) must be configured separately at the system level. Point nginx at `./result/` for the static files and proxy `/api/` to `localhost:3001`.

## Routes

| Path | Page |
|---|---|
| `/` | Today — cycle card, nutrition, water, habits, check-in |
| `/day` | Day planner — timeline, task scheduling, smart fill |
| `/inbox` | Inbox — natural-language task entry |
| `/insights` | Insights — HRV, sleep by phase, health reports, experiments |
| `/coach` | AI Coach — Gemini-backed chat with actionable proposals |
| `/settings` | Settings — profile, cycle, office days, bedtime, goals |

## Repository

```
git@git.mundus.in:tanmay/my-wellness-compass.git
```

## Database schema

Schema is in `server/schema.sql`. All statements are idempotent (`CREATE TABLE IF NOT EXISTS`, `INSERT … ON CONFLICT DO NOTHING`), so the file can be re-applied safely after changes:

```bash
psql -h localhost -p 5432 -d wellness -f server/schema.sql
```
