import { Router } from "express";
import { db, DEMO_USER } from "../db.js";

const r = Router();

// GET /api/energy-log?date=YYYY-MM-DD
// GET /api/energy-log/latest
r.get("/latest", async (_req, res) => {
  try {
    console.log("[energy-log/latest] GET");
    const { rows } = await db.query(
      "SELECT morning_energy, evening_energy, log_date FROM energy_logs WHERE user_id=$1 ORDER BY log_date DESC LIMIT 1",
      [DEMO_USER]
    );
    console.log("[energy-log/latest] result", rows[0] ?? null);
    res.json(rows[0] ?? null);
  } catch (err) {
    console.error("[energy-log/latest] error", err);
    res.status(500).json({ error: (err as Error).message });
  }
});

r.get("/", async (req, res) => {
  try {
    const { date } = req.query as Record<string, string>;
    if (!date) return res.status(400).json({ error: "date required" });
    console.log("[energy-log] GET", { date });
    const { rows } = await db.query(
      "SELECT * FROM energy_logs WHERE user_id=$1 AND log_date=$2",
      [DEMO_USER, date]
    );
    console.log("[energy-log] result", rows[0] ?? null);
    res.json(rows[0] ?? null);
  } catch (err) {
    console.error("[energy-log] GET error", err);
    res.status(500).json({ error: (err as Error).message });
  }
});

// PUT /api/energy-log — upsert by (user_id, log_date)
r.put("/", async (req, res) => {
  try {
    const { log_date, morning_energy, evening_energy, cycle_day, cycle_week, note } = req.body;
    console.log("[energy-log] PUT", { log_date, morning_energy, evening_energy, cycle_day, cycle_week });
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
    console.log("[energy-log] PUT result", rows[0]);
    res.json(rows[0]);
  } catch (err) {
    console.error("[energy-log] PUT error", err);
    res.status(500).json({ error: (err as Error).message });
  }
});

export default r;
