import { useEffect, useState } from "react";
import { loadOverrides, hydrateCustomizationsFromSupabase, type Domain, type OverrideMap } from "@/lib/customizations";

/** Reactive subscription to a customization domain. Hydrates from Supabase on mount. */
export function useCustomizations(domain: Domain): OverrideMap {
  const [map, setMap] = useState<OverrideMap>(() => loadOverrides(domain));

  useEffect(() => {
    // Hydrate from Supabase (restores data if localStorage was cleared)
    hydrateCustomizationsFromSupabase(domain).then((remote) => {
      if (remote) setMap(remote);
    });

    const onChange = (e: Event) => {
      const ce = e as CustomEvent<{ domain: Domain }>;
      if (!ce.detail || ce.detail.domain === domain) {
        setMap(loadOverrides(domain));
      }
    };
    const onStorage = (e: StorageEvent) => {
      if (e.key && e.key.startsWith("custom:")) setMap(loadOverrides(domain));
    };
    window.addEventListener("custom:changed", onChange);
    window.addEventListener("storage", onStorage);
    return () => {
      window.removeEventListener("custom:changed", onChange);
      window.removeEventListener("storage", onStorage);
    };
  }, [domain]);

  return map;
}
