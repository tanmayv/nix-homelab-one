import { Router } from "express";
import { db, DEMO_USER } from "../db.js";

const r = Router();

// GET /api/reflections?kind=&period_start=  (single)
// GET /api/reflections?limit=20             (list)
// GET /api/reflections?from=YYYY-MM-DD      (range, for reminders)
r.get("/", async (req, res) => {
  const { kind, period_start, limit, from } = req.query as Record<string, string>;

  if (from) {
    const { rows } = await db.query(
      "SELECT * FROM reflections WHERE user_id=$1 AND period_start>=$2",
      [DEMO_USER, from]
    );
    return res.json(rows);
  }

  if (limit) {
    const { rows } = await db.query(
      "SELECT * FROM reflections WHERE user_id=$1 ORDER BY period_start DESC LIMIT $2",
      [DEMO_USER, parseInt(limit, 10)]
    );
    return res.json(rows);
  }

  if (kind && period_start) {
    const { rows } = await db.query(
      "SELECT * FROM reflections WHERE user_id=$1 AND kind=$2 AND period_start=$3",
      [DEMO_USER, kind, period_start]
    );
    return res.json(rows[0] ?? null);
  }

  res.status(400).json({ error: "kind+period_start, limit, or from required" });
});

// PUT /api/reflections — upsert by (user_id, kind, period_start)
r.put("/", async (req, res) => {
  const { kind, period_start, answers } = req.body;
  const { rows } = await db.query(
    `INSERT INTO reflections (user_id, kind, period_start, answers)
     VALUES ($1,$2,$3,$4)
     ON CONFLICT (user_id, kind, period_start) DO UPDATE SET answers = EXCLUDED.answers
     RETURNING *`,
    [DEMO_USER, kind, period_start, JSON.stringify(answers ?? {})]
  );
  res.json(rows[0]);
});

export default r;
