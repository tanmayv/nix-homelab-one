import { Router } from "express";
import { db, DEMO_USER } from "../db.js";

const r = Router();

// GET /api/energy-log?date=YYYY-MM-DD
// GET /api/energy-log/latest
r.get("/latest", async (_req, res) => {
  const { rows } = await db.query(
    "SELECT morning_energy, evening_energy, log_date FROM energy_logs WHERE user_id=$1 ORDER BY log_date DESC LIMIT 1",
    [DEMO_USER]
  );
  res.json(rows[0] ?? null);
});

r.get("/", async (req, res) => {
  const { date } = req.query as Record<string, string>;
  if (!date) return res.status(400).json({ error: "date required" });
  const { rows } = await db.query(
    "SELECT * FROM energy_logs WHERE user_id=$1 AND log_date=$2",
    [DEMO_USER, date]
  );
  res.json(rows[0] ?? null);
});

// PUT /api/energy-log — upsert by (user_id, log_date)
r.put("/", async (req, res) => {
  const { log_date, morning_energy, evening_energy, cycle_day, cycle_week, note } = req.body;
  const { rows } = await db.query(
    `INSERT INTO energy_logs (user_id, log_date, morning_energy, evening_energy, cycle_day, cycle_week, note)
     VALUES ($1,$2,$3,$4,$5,$6,$7)
     ON CONFLICT (user_id, log_date) DO UPDATE SET
       morning_energy = COALESCE(EXCLUDED.morning_energy, energy_logs.morning_energy),
       evening_energy = COALESCE(EXCLUDED.evening_energy, energy_logs.evening_energy),
       cycle_day      = COALESCE(EXCLUDED.cycle_day,      energy_logs.cycle_day),
       cycle_week     = COALESCE(EXCLUDED.cycle_week,     energy_logs.cycle_week),
       note           = COALESCE(EXCLUDED.note,           energy_logs.note)
     RETURNING *`,
    [DEMO_USER, log_date, morning_energy ?? null, evening_energy ?? null,
     cycle_day ?? null, cycle_week ?? null, note ?? null]
  );
  res.json(rows[0]);
});

export default r;
