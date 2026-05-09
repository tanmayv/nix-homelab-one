import { Router } from "express";
import { db, DEMO_USER } from "../db.js";

const r = Router();

// GET /api/cycle-entries?limit=12
r.get("/", async (req, res) => {
  const limit = parseInt((req.query.limit as string) ?? "12", 10);
  const { rows } = await db.query(
    "SELECT * FROM cycle_entries WHERE user_id=$1 ORDER BY start_date DESC LIMIT $2",
    [DEMO_USER, limit]
  );
  res.json(rows);
});

// POST /api/cycle-entries
r.post("/", async (req, res) => {
  const { start_date, end_date, cycle_length, notes } = req.body;
  const { rows } = await db.query(
    `INSERT INTO cycle_entries (user_id, start_date, end_date, cycle_length, notes)
     VALUES ($1,$2,$3,$4,$5) RETURNING *`,
    [DEMO_USER, start_date, end_date ?? null, cycle_length ?? null, notes ?? null]
  );
  res.status(201).json(rows[0]);
});

// PATCH /api/cycle-entries/:id
r.patch("/:id", async (req, res) => {
  const fields = req.body as Record<string, unknown>;
  const keys = Object.keys(fields);
  if (keys.length === 0) return res.json({});
  const sets = keys.map((k, i) => `"${k}" = $${i + 1}`).join(", ");
  const vals = [...keys.map((k) => fields[k]), req.params.id, DEMO_USER];
  const { rows } = await db.query(
    `UPDATE cycle_entries SET ${sets} WHERE id=$${keys.length + 1} AND user_id=$${keys.length + 2} RETURNING *`,
    vals
  );
  res.json(rows[0]);
});

export default r;
