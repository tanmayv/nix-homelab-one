import { Router } from "express";
import { db, DEMO_USER } from "../db.js";

const r = Router();

// GET /api/salon-visits/latest
r.get("/latest", async (_req, res) => {
  const { rows } = await db.query(
    "SELECT * FROM salon_visits WHERE user_id=$1 ORDER BY visited_at DESC LIMIT 1",
    [DEMO_USER]
  );
  res.json(rows[0] ?? null);
});

// POST /api/salon-visits
r.post("/", async (req, res) => {
  const { visited_at, notes } = req.body;
  const { rows } = await db.query(
    "INSERT INTO salon_visits (user_id, visited_at, notes) VALUES ($1,$2,$3) RETURNING *",
    [DEMO_USER, visited_at, notes ?? null]
  );
  res.status(201).json(rows[0]);
});

export default r;
