import { Router } from "express";
import { db, DEMO_USER } from "../db.js";

const r = Router();

// GET /api/daily-log?date=YYYY-MM-DD
r.get("/", async (req, res) => {
  const { date, from } = req.query as Record<string, string>;
  if (from) {
    const { rows } = await db.query(
      "SELECT * FROM daily_logs WHERE user_id=$1 AND log_date>=$2 ORDER BY log_date",
      [DEMO_USER, from]
    );
    return res.json(rows);
  }
  if (date) {
    const { rows } = await db.query(
      "SELECT * FROM daily_logs WHERE user_id=$1 AND log_date=$2",
      [DEMO_USER, date]
    );
    return res.json(rows[0] ?? null);
  }
  res.status(400).json({ error: "date or from required" });
});

// PUT /api/daily-log  — upsert by (user_id, log_date)
r.put("/", async (req, res) => {
  const { log_date, water_glasses, mindfulness_minutes, notes } = req.body;
  const { rows } = await db.query(
    `INSERT INTO daily_logs (user_id, log_date, water_glasses, mindfulness_minutes, notes)
     VALUES ($1,$2,$3,$4,$5)
     ON CONFLICT (user_id, log_date) DO UPDATE SET
       water_glasses       = COALESCE(EXCLUDED.water_glasses,       daily_logs.water_glasses),
       mindfulness_minutes = COALESCE(EXCLUDED.mindfulness_minutes, daily_logs.mindfulness_minutes),
       notes               = COALESCE(EXCLUDED.notes,               daily_logs.notes)
     RETURNING *`,
    [DEMO_USER, log_date, water_glasses ?? null, mindfulness_minutes ?? null, notes ?? null]
  );
  res.json(rows[0]);
});

export default r;
