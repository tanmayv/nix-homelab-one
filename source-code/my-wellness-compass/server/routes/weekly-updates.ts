import { Router } from "express";
import { db, DEMO_USER } from "../db.js";

const r = Router();

// GET /api/weekly-updates?week_start=YYYY-MM-DD  or  ?limit=8
r.get("/", async (req, res) => {
  const { week_start, limit } = req.query as Record<string, string>;

  if (week_start) {
    const { rows } = await db.query(
      "SELECT * FROM weekly_updates WHERE user_id=$1 AND week_start=$2",
      [DEMO_USER, week_start]
    );
    return res.json(rows[0] ?? null);
  }

  const lim = parseInt(limit ?? "8", 10);
  const { rows } = await db.query(
    "SELECT * FROM weekly_updates WHERE user_id=$1 ORDER BY week_start DESC LIMIT $2",
    [DEMO_USER, lim]
  );
  res.json(rows);
});

// PUT /api/weekly-updates — upsert by (user_id, week_start)
r.put("/", async (req, res) => {
  const { week_start, produced, blockers, next_week } = req.body;
  const { rows } = await db.query(
    `INSERT INTO weekly_updates (user_id, week_start, produced, blockers, next_week)
     VALUES ($1,$2,$3,$4,$5)
     ON CONFLICT (user_id, week_start) DO UPDATE SET
       produced  = EXCLUDED.produced,
       blockers  = EXCLUDED.blockers,
       next_week = EXCLUDED.next_week
     RETURNING *`,
    [DEMO_USER, week_start, produced ?? null, blockers ?? null, next_week ?? null]
  );
  res.json(rows[0]);
});

export default r;
