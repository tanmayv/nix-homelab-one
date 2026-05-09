import { useEffect, useCallback, useState } from "react";

export function useWaterReminder(intervalMinutes: number = 60, enabled: boolean = true) {
  const [permissionGranted, setPermissionGranted] = useState(false);

  const requestPermission = useCallback(async () => {
    if (!("Notification" in window)) return false;
    if (Notification.permission === "granted") {
      setPermissionGranted(true);
      return true;
    }
    const result = await Notification.requestPermission();
    const granted = result === "granted";
    setPermissionGranted(granted);
    return granted;
  }, []);

  useEffect(() => {
    if (!enabled || !permissionGranted) return;

    const interval = setInterval(() => {
      new Notification("💧 Time to drink water!", {
        body: "Stay hydrated — have a glass of water now.",
        icon: "💧",
      });
    }, intervalMinutes * 60 * 1000);

    return () => clearInterval(interval);
  }, [intervalMinutes, enabled, permissionGranted]);

  return { requestPermission, permissionGranted };
}
