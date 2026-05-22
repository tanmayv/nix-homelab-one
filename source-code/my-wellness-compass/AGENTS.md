# AGENTS.md — My Wellness Compass

> Read CLAUDE.md first for the full project overview, tech stack, routes, database schema, and architecture. This file adds agent-specific working conventions on top of that.

---

## Git discipline — commit and push often

**Commit after every meaningful unit of work.** Don't batch unrelated changes into one commit. Push to the remote after each commit so progress is never silently lost.

**Always ask the user before committing or pushing.** Confirm the app is stable and they are happy with the changes before running `git commit` or `git push`. Example: "The changes look good — want me to commit and push this to git.mundus.in?"

```bash
git add <specific files>
git commit -m "short description of what and why"
git push origin main   # or the current branch
```

Good commit cadence:
- After creating or updating a component
- After adding a new API route or schema column
- After adding a new hook or utility
- After fixing a bug
- After running and confirming tests pass

Never commit: `.env`, `.env.server`, secrets, generated `dist/`, `node_modules/`, or `.pgdata/`.

---

## Development — running locally with a test database

The app runs fully locally with no external services. Three processes are needed:
1. **PostgreSQL** — local cluster in `.pgdata/`
2. **Express API** — `server/index.ts` on port 3001
3. **Vite** — React frontend on port 8080 (proxies `/api/*` to Express)

### One-command start (via Nix)

```bash
nix run           # starts PostgreSQL + API + Vite together
```

On first run this initialises a PostgreSQL cluster in `.pgdata/`, creates the `wellness` database, and applies `server/schema.sql`. Subsequent runs skip init and start everything immediately.

```bash
nix run .#db       # start only PostgreSQL
nix run .#server   # start only Express API on :3001 (requires Postgres already running)
nix develop        # drop into a shell with node22 + psql available
```

To start processes in separate terminals (useful during active development — lets you restart the API without killing the frontend):

```bash
# Terminal 1
nix run .#db

# Terminal 2
nix run .#server   # or: DATABASE_URL=postgres://localhost:5432/wellness npx tsx server/index.ts

# Terminal 3
npm run dev        # http://localhost:8080
```

### Manual start (without Nix)

Requires Node 20+ and PostgreSQL 15+ already installed.

```bash
# Terminal 1 — PostgreSQL (skip if already running externally)
initdb -D .pgdata --no-locale --encoding=UTF8 --auth=trust
echo "listen_addresses='localhost'" >> .pgdata/postgresql.conf
pg_ctl -D .pgdata -l .pgdata/server.log start
createdb -h localhost wellness
psql -h localhost -d wellness -f server/schema.sql

# Terminal 2 — Express API
DATABASE_URL=postgres://localhost:5432/wellness PORT=3001 npx tsx server/index.ts

# Terminal 3 — Vite frontend
npm run dev       # http://localhost:8080
```

Or use the `npm start` convenience script (requires `concurrently`):
```bash
DATABASE_URL=postgres://localhost:5432/wellness npm start
```

### Verify it's working

```bash
curl http://localhost:3001/api/profile        # should return demo user JSON
curl http://localhost:8080/api/profile        # same, via Vite proxy
```

### Schema changes

Edit `server/schema.sql` directly (it's the single source of truth for local dev). To apply a change to an existing cluster:

```bash
psql -h localhost -d wellness -f server/schema.sql
# schema.sql uses CREATE TABLE IF NOT EXISTS and CREATE OR REPLACE, so it's safe to re-run
```

---

## Deployment — production with a real database

### Infrastructure needed

| Component | Recommendation |
|---|---|
| **PostgreSQL** | Managed service: [Neon](https://neon.tech), [Railway](https://railway.app), or a VPS with PostgreSQL |
| **API server** | Any Node.js host: Railway, Render, Fly.io, or a VPS |
| **Frontend** | Serve the `dist/` build from the same host, or any static host (Cloudflare Pages, etc.) |

### Step 1 — provision and seed the database

```bash
# Get a connection string from your provider, e.g.:
# postgresql://user:password@host:5432/wellness?sslmode=require

psql "$DATABASE_URL" -f server/schema.sql
```

### Step 2 — configure environment

Create an `.env.server` file on the server (never commit it):

```bash
DATABASE_URL=postgresql://user:password@host:5432/wellness?sslmode=require
PORT=3001
ALLOWED_ORIGINS=https://your-domain.com
```

### Step 3 — build and start

```bash
npm install --legacy-peer-deps
npm run build           # outputs frontend to dist/

# Start the API (make sure .env.server is present or env vars are set)
npx tsx server/index.ts
```

Serve `dist/` from the same server (e.g. nginx pointing `/` to `dist/index.html` and `/api` to the Express process), or from a separate static host with `VITE_API_URL` set to the Express server's public URL.

### Environment variables reference

| Variable | Default | Required in prod? |
|---|---|---|
| `DATABASE_URL` | `postgres://localhost:5432/wellness` | Yes — point at prod DB |
| `PORT` | `3001` | Only if you need a different port |
| `ALLOWED_ORIGINS` | `http://localhost:8080,...` | Yes — set to your domain |
| `VITE_API_URL` | `""` (relative `/api`) | Only if frontend and API are on different origins |

---

## Testing

```bash
npm test             # single vitest pass
npm run test:watch   # watch mode
```

Run tests before committing if you touched logic in `src/lib/` or `src/hooks/`.

---

## Logging conventions

Logging is the primary debugging tool during development. Use it aggressively — it's cheap to add and invaluable when chasing down 500s or unexpected behaviour.

### Server-side (Express routes)

Log at the start of every request handler and before every database query. Include the key inputs so you can replay the issue without needing a debugger.

```ts
// At the top of each route handler
console.log("[energy-log/latest] GET", { userId: DEMO_USER });

// Before a DB query
console.log("[energy-log] query", { date, userId: DEMO_USER });
const { rows } = await db.query(...);
console.log("[energy-log] result", rows[0] ?? null);

// On error — always log the full error before responding
catch (err) {
  console.error("[energy-log/latest] error", err);
  res.status(500).json({ error: (err as Error).message });
}
```

Prefix every log with `[route-name]` so you can grep the terminal output.

When adding a new route, wrap the entire handler in try/catch and log the error — the default Express error handler suppresses details from the console.

### Client-side (React components / hooks)

Log API calls and their responses so you can see the round-trip in the browser console without opening the Network tab.

```ts
console.log("[useEnergyLog] fetching", date);
const data = await api.getEnergyLog(date);
console.log("[useEnergyLog] result", data);
```

Log state transitions that affect visible UI (loading → loaded → error). This makes it easy to confirm the right data reached the component.

### What to log

| When | Log |
|---|---|
| Route handler entry | method, path, key query/body params |
| Before each DB query | SQL params (not the full SQL) |
| After each DB query | row count or first row |
| API client call | function name, arguments |
| API client response | status code, response body |
| Unexpected branch / fallback | clear message explaining why |
| Caught error | full error object (`console.error`) |

### What NOT to log

- Full SQL strings (use the params instead)
- Passwords, tokens, or sensitive body fields
- High-frequency events inside render loops

---

## Key constraints

- **No auth.** All API calls use `DEMO_USER = "00000000-0000-0000-0000-000000000001"` (hardcoded in `server/db.ts`). Never add a login flow.
- **Mobile-first.** Max width `max-w-md`. Always add `pb-20` / `pb-24` bottom padding to clear `BottomNav`.

---

## Making schema changes

1. Edit `server/schema.sql` — add the new table or column using `IF NOT EXISTS` / `ADD COLUMN IF NOT EXISTS` guards
2. Apply to local dev cluster: `psql -h localhost -d wellness -f server/schema.sql`
3. Apply to production: `psql "$DATABASE_URL" -f server/schema.sql`
4. Add the corresponding route in `server/routes/` and register it in `server/index.ts`
5. Add the API client function to `src/lib/apiClient.ts`

---

## Browser testing with Playwright MCP

This repo ships a `.mcp.json` that configures a headless Playwright MCP server. When Claude Code loads this project with the MCP server active, browser tools (navigate, click, type, screenshot, read DOM) are available directly in the conversation.

**Workflow:**
1. Start the app: `nix run` (or start services manually)
2. Tell Claude: "the app is running, please test it" — Claude will use the Playwright MCP tools to interact with the app headlessly

**What Claude can test via Playwright:**
- Navigate to any route (`/`, `/todo`, `/rhythm`, `/coach`, `/insights`, `/settings`)
- Click buttons, fill forms, scroll
- Take screenshots for visual verification
- Read the DOM to assert content

---

## What to check before opening a PR

- [ ] `npm test` passes
- [ ] `npm run build` succeeds with no type errors
- [ ] App tested in browser (via Playwright MCP or manual) on changed route(s)
- [ ] No hardcoded secrets or user data committed
- [ ] Confirm with user before committing and pushing
