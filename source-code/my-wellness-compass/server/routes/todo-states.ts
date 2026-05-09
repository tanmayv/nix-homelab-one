import { Router } from "express";
import { db, DEMO_USER } from "../db.js";

const r = Router();

// GET /api/todo-state?date=YYYY-MM-DD
// GET /api/todo-states?from=YYYY-MM-DD
r.get("/", async (req, res) => {
  const { date } = req.query as Record<string, string>;
  if (!date) return res.status(400).json({ error: "date required" });
  const { rows } = await db.query(
    "SELECT day_state FROM todo_day_states WHERE user_id=$1 AND state_date=$2",
    [DEMO_USER, date]
  );
  res.json(rows[0] ?? null);
});

r.get("/range", async (req, res) => {
  const { from } = req.query as Record<string, string>;
  if (!from) return res.status(400).json({ error: "from required" });
  const { rows } = await db.query(
    "SELECT state_date, day_state FROM todo_day_states WHERE user_id=$1 AND state_date>=$2 ORDER BY state_date",
    [DEMO_USER, from]
  );
  res.json(rows);
});

// PUT /api/todo-state — upsert by (user_id, state_date)
r.put("/", async (req, res) => {
  const { state_date, day_state } = req.body;
  await db.query(
    `INSERT INTO todo_day_states (user_id, state_date, day_state)
     VALUES ($1,$2,$3)
     ON CONFLICT (user_id, state_date) DO UPDATE SET day_state = EXCLUDED.day_state`,
    [DEMO_USER, state_date, JSON.stringify(day_state ?? {})]
  );
  res.json({ ok: true });
});

export default r;
