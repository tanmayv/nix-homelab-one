import { Router } from "express";
import { db, DEMO_USER } from "../db.js";

const r = Router();

// ── Overstim events ──────────────────────────────────────────────────────────

// GET /api/events/overstim?from=YYYY-MM-DD  or  ?limit=5
r.get("/overstim", async (req, res) => {
  const { from, limit } = req.query as Record<string, string>;
  if (limit) {
    const { rows } = await db.query(
      "SELECT event_date, source, inferred_tags FROM overstim_events WHERE user_id=$1 ORDER BY triggered_at DESC LIMIT $2",
      [DEMO_USER, parseInt(limit, 10)]
    );
    return res.json(rows);
  }
  if (from) {
    const { rows } = await db.query(
      "SELECT * FROM overstim_events WHERE user_id=$1 AND event_date>=$2 ORDER BY triggered_at DESC",
      [DEMO_USER, from]
    );
    return res.json(rows);
  }
  res.status(400).json({ error: "from or limit required" });
});

// POST /api/events/overstim
r.post("/overstim", async (req, res) => {
  const {
    event_date, source, cycle_week, cycle_day, cycle_phase,
    is_office_day, is_weekend, morning_energy,
    inferred_reason, inferred_tags, context_snapshot,
  } = req.body;
  const { rows } = await db.query(
    `INSERT INTO overstim_events
       (user_id,event_date,source,cycle_week,cycle_day,cycle_phase,
        is_office_day,is_weekend,morning_energy,inferred_reason,inferred_tags,context_snapshot)
     VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12) RETURNING *`,
    [DEMO_USER, event_date, source, cycle_week ?? null, cycle_day ?? null,
     cycle_phase ?? null, is_office_day ?? null, is_weekend ?? null,
     morning_energy ?? null, inferred_reason ?? null,
     JSON.stringify(inferred_tags ?? []), context_snapshot ? JSON.stringify(context_snapshot) : null]
  );
  res.status(201).json(rows[0]);
});

// ── High-energy events ───────────────────────────────────────────────────────

// GET /api/events/high-energy?from=YYYY-MM-DD
r.get("/high-energy", async (req, res) => {
  const { from } = req.query as Record<string, string>;
  if (!from) return res.status(400).json({ error: "from required" });
  const { rows } = await db.query(
    "SELECT * FROM high_energy_events WHERE user_id=$1 AND event_date>=$2 ORDER BY triggered_at DESC",
    [DEMO_USER, from]
  );
  res.json(rows);
});

// POST /api/events/high-energy
r.post("/high-energy", async (req, res) => {
  const {
    event_date, source, intent, cycle_week, cycle_day, cycle_phase,
    is_office_day, is_weekend, morning_energy, context_snapshot,
  } = req.body;
  const { rows } = await db.query(
    `INSERT INTO high_energy_events
       (user_id,event_date,source,intent,cycle_week,cycle_day,cycle_phase,
        is_office_day,is_weekend,morning_energy,context_snapshot)
     VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11) RETURNING *`,
    [DEMO_USER, event_date, source, intent ?? null, cycle_week ?? null,
     cycle_day ?? null, cycle_phase ?? null, is_office_day ?? null,
     is_weekend ?? null, morning_energy ?? null,
     context_snapshot ? JSON.stringify(context_snapshot) : null]
  );
  res.status(201).json(rows[0]);
});

export default r;
