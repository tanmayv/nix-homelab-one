# Ultrahuman Ring MCP — Setup Guide

How to add the Ultrahuman Ring MCP server to a copy of the Wellness app so Claude Code can read your ring data directly in conversation.

---

## What this gives you

Five tools available to Claude Code in any conversation inside the project:

| Tool | What it returns |
|---|---|
| `get_sleep` | Sleep score, duration, stages (deep/REM/light/awake), restfulness, restoration, timing |
| `get_movement` | Movement score, steps, active minutes, MET minutes |
| `get_recovery` | Recovery score, HRV, resting HR, skin temperature, SpO2 |
| `get_all_metrics` | All of the above in one call |
| `get_period_prediction` | 28 days of skin temperature + calendar-based cycle prediction |

---

## Prerequisites

- Node.js 18+ installed
- The wellness app repo on your machine (with `server/` folder intact)
- An Ultrahuman Ring with the mobile app installed

---

## Step 1 — Install the MCP SDK dependency

In the project root, run:

```bash
npm install @modelcontextprotocol/sdk --legacy-peer-deps
```

Also make sure `tsx` and `dotenv-cli` are available (they're used to run the MCP server):

```bash
npm install --save-dev tsx dotenv-cli --legacy-peer-deps
```

---

## Step 2 — Create the MCP server file

Create `server/mcp/ultrahuman.ts` in your project. The full source is in the original Wellness Compass project at the same path — copy it across verbatim.

Key points about what it does:
- Runs as a **stdio MCP server** using `@modelcontextprotocol/sdk`
- Calls `https://partner.ultrahuman.com/api/v1/partner/daily_metrics?date=YYYY-MM-DD`
- Authenticates using `Authorization: <token>` header (no `Bearer` prefix)
- Reads credentials from environment variables

---

## Step 3 — Get your credentials

### ULTRAHUMAN_TOKEN (short-lived, regenerate when expired)

1. Open the **Ultrahuman app** on your phone
2. Tap **Profile** (bottom-right)
3. Tap **Share Data**
4. Tap **Generate Authorization Code**
5. Copy the code — this is your `ULTRAHUMAN_TOKEN`

> This token expires. If API calls return `401 Unauthorized`, go back to the app and generate a new one.

### ULTRAHUMAN_ACCESS_CODE (permanent)

This is a fixed partner code tied to the integration. For this app it is:

```
KAMXPYTZ
```

---

## Step 4 — Add credentials to .env.server

Open (or create) `.env.server` in the project root and add:

```env
# Ultrahuman Ring Partner API
ULTRAHUMAN_TOKEN=<paste your Authorization Code here>
ULTRAHUMAN_ACCESS_CODE=KAMXPYTZ
```

> Never commit `.env.server` to git — it contains your personal token.

---

## Step 5 — Create .mcp.json

Create `.mcp.json` in the project root:

```json
{
  "mcpServers": {
    "ultrahuman-ring": {
      "command": "npx",
      "args": ["dotenv", "-e", ".env.server", "--", "tsx", "server/mcp/ultrahuman.ts"],
      "cwd": "."
    }
  }
}
```

This tells Claude Code to launch the MCP server automatically using your `.env.server` credentials whenever you open the project.

---

## Step 6 — Verify it works

Open Claude Code in the project directory. The MCP server starts automatically in the background. You can test it by asking:

> "Get my Ultrahuman sleep data for yesterday"

Claude Code will call `get_sleep` with yesterday's date and return your ring data.

If you see a connection error, check:
1. `ULTRAHUMAN_TOKEN` in `.env.server` is still valid (regenerate if needed)
2. `tsx` is installed (`npx tsx --version` should print a version)
3. `.mcp.json` is in the project root (not inside `server/`)

---

## Optional — Add Express API routes for the frontend

If you want the wellness app's frontend to also display ring data (not just Claude), add the routes file `server/routes/ultrahuman.ts` from the original project and register it in `server/index.ts`:

```ts
import ultrahumanRouter from "./routes/ultrahuman.js";
app.use("/api/ultrahuman", ultrahumanRouter);
```

Frontend helper functions are in `src/lib/apiClient.ts`:

```ts
getUltrahumanMetrics(date?)   // all metrics
getUltrahumanSleep(date?)     // sleep only
getUltrahumanMovement(date?)  // movement only
getUltrahumanRecovery(date?)  // recovery only
```

---

## Token refresh reminder

The `ULTRAHUMAN_TOKEN` is short-lived. When you start seeing `401` errors:

1. Ultrahuman app → Profile → Share Data → Generate Authorization Code
2. Copy the new code
3. Replace `ULTRAHUMAN_TOKEN=` value in `.env.server`
4. Restart Claude Code (the MCP server will pick up the new token)
