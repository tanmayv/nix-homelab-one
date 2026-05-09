// Lightweight India public-holiday list. Intentionally small + locally-maintained
// so we don't add an API dependency for a tiny visual cue.
// Format: "yyyy-MM-dd" → display name.

export const HOLIDAYS: Record<string, string> = {
  // 2025
  "2025-01-01": "New Year's Day",
  "2025-01-14": "Makar Sankranti / Pongal",
  "2025-01-26": "Republic Day",
  "2025-03-14": "Holi",
  "2025-03-31": "Eid al-Fitr",
  "2025-04-10": "Mahavir Jayanti",
  "2025-04-18": "Good Friday",
  "2025-05-01": "Labour Day",
  "2025-06-07": "Bakrid",
  "2025-08-15": "Independence Day",
  "2025-08-27": "Ganesh Chaturthi",
  "2025-10-02": "Gandhi Jayanti",
  "2025-10-21": "Diwali",
  "2025-12-25": "Christmas",

  // 2026
  "2026-01-01": "New Year's Day",
  "2026-01-14": "Makar Sankranti / Pongal",
  "2026-01-26": "Republic Day",
  "2026-03-04": "Holi",
  "2026-03-21": "Eid al-Fitr",
  "2026-03-31": "Mahavir Jayanti",
  "2026-04-03": "Good Friday",
  "2026-05-01": "Labour Day",
  "2026-05-27": "Bakrid",
  "2026-08-15": "Independence Day",
  "2026-09-15": "Ganesh Chaturthi",
  "2026-10-02": "Gandhi Jayanti",
  "2026-11-08": "Diwali",
  "2026-12-25": "Christmas",
};

export function isHoliday(date: Date): boolean {
  const key = `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, "0")}-${String(date.getDate()).padStart(2, "0")}`;
  return key in HOLIDAYS;
}

export function holidayName(date: Date): string | null {
  const key = `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, "0")}-${String(date.getDate()).padStart(2, "0")}`;
  return HOLIDAYS[key] ?? null;
}

export function isWeekend(date: Date): boolean {
  const d = date.getDay();
  return d === 0 || d === 6;
}
