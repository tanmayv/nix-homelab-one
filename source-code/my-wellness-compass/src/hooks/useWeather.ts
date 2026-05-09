import { useEffect, useState } from "react";

export interface Weather {
  tempC: number;
  feelsLikeC: number;
  code: number;
  isRainy: boolean;
  isHot: boolean;
  isCold: boolean;
  isPleasant: boolean;
  description: string;
  uvIndex: number;
}

const WMO: Record<number, string> = {
  0: "Clear sky", 1: "Mostly clear", 2: "Partly cloudy", 3: "Overcast",
  45: "Foggy", 48: "Foggy",
  51: "Light drizzle", 53: "Drizzle", 55: "Heavy drizzle",
  61: "Light rain", 63: "Rain", 65: "Heavy rain",
  71: "Light snow", 73: "Snow", 75: "Heavy snow",
  80: "Rain showers", 81: "Rain showers", 82: "Heavy showers",
  95: "Thunderstorm", 96: "Thunderstorm", 99: "Thunderstorm",
};

const CACHE_KEY = "weather:cache";
const CACHE_TTL = 30 * 60 * 1000; // 30 min

export function useWeather(lat?: number | null, lon?: number | null) {
  const [weather, setWeather] = useState<Weather | null>(null);

  useEffect(() => {
    if (lat == null || lon == null) return;

    const cacheKey = `${CACHE_KEY}:${lat.toFixed(2)},${lon.toFixed(2)}`;
    try {
      const raw = localStorage.getItem(cacheKey);
      if (raw) {
        const { ts, data } = JSON.parse(raw);
        if (Date.now() - ts < CACHE_TTL) {
          setWeather(data);
          return;
        }
      }
    } catch {}

    const url = `https://api.open-meteo.com/v1/forecast?latitude=${lat}&longitude=${lon}&current=temperature_2m,apparent_temperature,weather_code,uv_index`;
    fetch(url)
      .then(r => r.json())
      .then(json => {
        const c = json.current;
        if (!c) return;
        const code = c.weather_code as number;
        const tempC = c.temperature_2m as number;
        const w: Weather = {
          tempC,
          feelsLikeC: c.apparent_temperature ?? tempC,
          code,
          isRainy: [51,53,55,61,63,65,80,81,82,95,96,99].includes(code),
          isHot: tempC >= 32,
          isCold: tempC <= 15,
          isPleasant: tempC > 18 && tempC < 30 && ![45,48,61,63,65,80,81,82,95,96,99].includes(code),
          description: WMO[code] ?? "Clear",
          uvIndex: c.uv_index ?? 0,
        };
        setWeather(w);
        try { localStorage.setItem(cacheKey, JSON.stringify({ ts: Date.now(), data: w })); } catch {}
      })
      .catch(() => {});
  }, [lat, lon]);

  return weather;
}
