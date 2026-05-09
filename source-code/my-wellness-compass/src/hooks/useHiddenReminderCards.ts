import { useEffect, useState } from "react";
import { loadHiddenReminderCards, hydrateHiddenCardsFromSupabase, type ReminderCardId } from "@/lib/reminderCards";

export function useHiddenReminderCards(): Set<ReminderCardId> {
  const [hidden, setHidden] = useState<Set<ReminderCardId>>(loadHiddenReminderCards);

  useEffect(() => {
    // Hydrate from Supabase on mount
    hydrateHiddenCardsFromSupabase().then((remote) => {
      if (remote) setHidden(remote);
    });

    const onChange = () => setHidden(loadHiddenReminderCards());
    const onStorage = (e: StorageEvent) => {
      if (!e.key || e.key === "reminder-cards:hidden") onChange();
    };
    window.addEventListener("reminder-cards:changed", onChange);
    window.addEventListener("storage", onStorage);
    return () => {
      window.removeEventListener("reminder-cards:changed", onChange);
      window.removeEventListener("storage", onStorage);
    };
  }, []);

  return hidden;
}
