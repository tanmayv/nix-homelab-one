import "dotenv/config";
import express from "express";
import cors from "cors";

import profileRoutes       from "./routes/profile.js";
import dailyLogRoutes      from "./routes/daily-logs.js";
import mealRoutes          from "./routes/meals.js";
import cycleEntryRoutes    from "./routes/cycle-entries.js";
import energyLogRoutes     from "./routes/energy-logs.js";
import reflectionRoutes    from "./routes/reflections.js";
import weeklyUpdateRoutes  from "./routes/weekly-updates.js";
import todoStateRoutes     from "./routes/todo-states.js";
import targetRoutes        from "./routes/targets.js";
import customizationRoutes from "./routes/customizations.js";
import eventRoutes         from "./routes/events.js";
import salonRoutes         from "./routes/salon-visits.js";

const app = express();

const allowedOrigins = new Set(
  (process.env.ALLOWED_ORIGINS ?? "http://localhost:8080,http://localhost:4173,https://wellness.mundus.in")
    .split(",")
    .map((origin) => origin.trim())
    .filter(Boolean)
);

app.use((req, _res, next) => {
  console.log(`[api] ${req.method} ${req.path}`);
  next();
});

app.use(cors({
  origin(origin, callback) {
    if (!origin || allowedOrigins.has(origin)) {
      callback(null, true);
      return;
    }
    callback(new Error(`Origin not allowed by CORS: ${origin}`));
  },
}));
app.use(express.json({ limit: "2mb" }));

app.use("/api/profile",         profileRoutes);
app.use("/api/daily-log",       dailyLogRoutes);
app.use("/api/meals",           mealRoutes);
app.use("/api/cycle-entries",   cycleEntryRoutes);
app.use("/api/energy-log",      energyLogRoutes);
app.use("/api/reflections",     reflectionRoutes);
app.use("/api/weekly-updates",  weeklyUpdateRoutes);
app.use("/api/todo-state",      todoStateRoutes);
app.use("/api/todo-states",     todoStateRoutes);
app.use("/api/targets",         targetRoutes);
app.use("/api/customizations",  customizationRoutes);
app.use("/api/events",          eventRoutes);
app.use("/api/salon-visits",    salonRoutes);

app.use((err: Error, req: express.Request, res: express.Response, _next: express.NextFunction) => {
  console.error(`[api] error ${req.method} ${req.path}`, err);
  res.status(500).json({ error: err.message });
});

const PORT = process.env.PORT ?? 3001;
app.listen(PORT, () => console.log(`API server running on http://localhost:${PORT}`));
