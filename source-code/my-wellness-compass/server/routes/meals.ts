import { Router } from "express";
import { db, DEMO_USER } from "../db.js";

const r = Router();

// GET /api/meals?date=YYYY-MM-DD  or  ?from=YYYY-MM-DD
r.get("/", async (req, res) => {
  const { date, from } = req.query as Record<string, string>;
  if (from) {
    const { rows } = await db.query(
      "SELECT * FROM meals WHERE user_id=$1 AND log_date>=$2 ORDER BY log_date, created_at",
      [DEMO_USER, from]
    );
    return res.json(rows);
  }
  if (date) {
    const { rows } = await db.query(
      "SELECT * FROM meals WHERE user_id=$1 AND log_date=$2 ORDER BY created_at",
      [DEMO_USER, date]
    );
    return res.json(rows);
  }
  res.status(400).json({ error: "date or from required" });
});

// POST /api/meals
r.post("/", async (req, res) => {
  const { log_date, meal_type, description, calories, protein_g, carbs_g, fat_g, fiber_g, sugar_g, food_items } = req.body;
  const { rows } = await db.query(
    `INSERT INTO meals (user_id,log_date,meal_type,description,calories,protein_g,carbs_g,fat_g,fiber_g,sugar_g,food_items)
     VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11) RETURNING *`,
    [DEMO_USER, log_date, meal_type, description ?? null, calories ?? null,
     protein_g ?? null, carbs_g ?? null, fat_g ?? null, fiber_g ?? null, sugar_g ?? null,
     food_items ? JSON.stringify(food_items) : null]
  );
  res.status(201).json(rows[0]);
});

// DELETE /api/meals/:id
r.delete("/:id", async (req, res) => {
  await db.query("DELETE FROM meals WHERE id=$1 AND user_id=$2", [req.params.id, DEMO_USER]);
  res.json({ ok: true });
});

export default r;
