import { Pool } from "pg";

export const DEMO_USER = "00000000-0000-0000-0000-000000000001";

export const db = new Pool({
  connectionString: process.env.DATABASE_URL ?? "postgres://postgres@localhost:5432/wellness",
});
