import { Router } from "express";
import { db, DEMO_USER } from "../db.js";

const r = Router();

r.get("/", async (_req, res) => {
  const { rows } = await db.query("SELECT * FROM profiles WHERE user_id = $1", [DEMO_USER]);
  res.json(rows[0] ?? null);
});

r.patch("/", async (req, res) => {
  const fields = req.body as Record<string, unknown>;
  const keys = Object.keys(fields);
  if (keys.length === 0) return res.json({});
  const sets = keys.map((k, i) => `"${k}" = $${i + 1}`).join(", ");
  const vals = keys.map((k) => fields[k]);
  await db.query(
    `UPDATE profiles SET ${sets} WHERE user_id = '${DEMO_USER}'`,
    vals
  );
  const { rows } = await db.query("SELECT * FROM profiles WHERE user_id = $1", [DEMO_USER]);
  res.json(rows[0]);
});

export default r;
