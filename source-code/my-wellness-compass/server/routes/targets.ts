import { Router } from "express";
import { db, DEMO_USER } from "../db.js";

const r = Router();

// GET /api/targets?cadence=weekly&period_key=2026-04-20
r.get("/", async (req, res) => {
  const { cadence, period_key } = req.query as Record<string, string>;
  if (!cadence || !period_key) return res.status(400).json({ error: "cadence and period_key required" });
  const { rows } = await db.query(
    "SELECT completions FROM target_states WHERE user_id=$1 AND cadence=$2 AND period_key=$3",
    [DEMO_USER, cadence, period_key]
  );
  res.json(rows[0] ?? null);
});

// PUT /api/targets — upsert
r.put("/", async (req, res) => {
  const { cadence, period_key, completions } = req.body;
  await db.query(
    `INSERT INTO target_states (user_id, cadence, period_key, completions)
     VALUES ($1,$2,$3,$4)
     ON CONFLICT (user_id, cadence, period_key) DO UPDATE SET completions = EXCLUDED.completions`,
    [DEMO_USER, cadence, period_key, JSON.stringify(completions ?? {})]
  );
  res.json({ ok: true });
});

export default r;
