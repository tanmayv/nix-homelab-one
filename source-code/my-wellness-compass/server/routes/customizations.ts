import { Router } from "express";
import { db, DEMO_USER } from "../db.js";

const r = Router();

// GET /api/customizations?domain=skincare
r.get("/", async (req, res) => {
  const { domain } = req.query as Record<string, string>;
  if (!domain) return res.status(400).json({ error: "domain required" });
  const { rows } = await db.query(
    "SELECT item_id, hidden, label, detail FROM user_customizations WHERE user_id=$1 AND domain=$2",
    [DEMO_USER, domain]
  );
  res.json(rows);
});

// PUT /api/customizations — bulk upsert rows + delete removed items
// Body: { domain, rows: [{item_id, hidden, label, detail}], keepIds: string[] }
r.put("/", async (req, res) => {
  const { domain, rows: items, keepIds } = req.body as {
    domain: string;
    rows: { item_id: string; hidden: boolean; label?: string; detail?: string }[];
    keepIds: string[];
  };

  const client = await db.connect();
  try {
    await client.query("BEGIN");

    for (const item of items) {
      await client.query(
        `INSERT INTO user_customizations (user_id, domain, item_id, hidden, label, detail)
         VALUES ($1,$2,$3,$4,$5,$6)
         ON CONFLICT (user_id, domain, item_id) DO UPDATE SET
           hidden = EXCLUDED.hidden, label = EXCLUDED.label, detail = EXCLUDED.detail`,
        [DEMO_USER, domain, item.item_id, item.hidden, item.label ?? null, item.detail ?? null]
      );
    }

    if (keepIds && keepIds.length > 0) {
      const placeholders = keepIds.map((_, i) => `$${i + 3}`).join(",");
      await client.query(
        `DELETE FROM user_customizations WHERE user_id=$1 AND domain=$2 AND item_id NOT IN (${placeholders})`,
        [DEMO_USER, domain, ...keepIds]
      );
    } else if (keepIds && keepIds.length === 0) {
      await client.query(
        "DELETE FROM user_customizations WHERE user_id=$1 AND domain=$2",
        [DEMO_USER, domain]
      );
    }

    await client.query("COMMIT");
    res.json({ ok: true });
  } catch (e) {
    await client.query("ROLLBACK");
    throw e;
  } finally {
    client.release();
  }
});

export default r;
