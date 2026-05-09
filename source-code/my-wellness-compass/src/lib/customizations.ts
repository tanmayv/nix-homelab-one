// Lightweight customization store backed by localStorage with API write-through.
// Reads are synchronous (localStorage). Writes go to localStorage immediately and
// the backend asynchronously so data survives a device reset / iOS storage clear.

import * as api from "@/lib/apiClient";

export interface Override {
  hidden?: boolean;
  label?: string;
  detail?: string;
}

export type OverrideMap = Record<string, Override>;

export type Domain = "skincare" | "supplements" | "todo" | "rhythm";

const KEY: Record<Domain, string> = {
  skincare: "custom:skincare",
  supplements: "custom:supplements",
  todo: "custom:todo",
  rhythm: "custom:rhythm",
};

export function loadOverrides(domain: Domain): OverrideMap {
  try {
    const raw = localStorage.getItem(KEY[domain]);
    if (raw) return JSON.parse(raw);
  } catch {
    // ignore
  }
  return {};
}

function saveOverridesLocal(domain: Domain, map: OverrideMap) {
  try {
    localStorage.setItem(KEY[domain], JSON.stringify(map));
  } catch {}
  window.dispatchEvent(new CustomEvent("custom:changed", { detail: { domain } }));
}

export function saveOverrides(domain: Domain, map: OverrideMap) {
  saveOverridesLocal(domain, map);
  void pushOverridesToApi(domain, map);
}

async function pushOverridesToApi(domain: Domain, map: OverrideMap) {
  try {
    const rows = Object.entries(map).map(([item_id, o]) => ({
      item_id,
      hidden: o.hidden ?? false,
      label: o.label ?? null,
      detail: o.detail ?? null,
    }));
    const keepIds = Object.keys(map);
    await api.upsertCustomizations(domain, rows, keepIds);
  } catch {
    // non-fatal — data is still in localStorage
  }
}

export async function hydrateCustomizationsFromSupabase(domain: Domain): Promise<OverrideMap | null> {
  try {
    const data = await api.getCustomizations(domain);
    if (!data || data.length === 0) return null;

    const remote: OverrideMap = {};
    for (const row of data) {
      const o: Override = {};
      if (row.hidden) o.hidden = true;
      if (row.label) o.label = row.label;
      if (row.detail) o.detail = row.detail;
      if (Object.keys(o).length > 0) remote[row.item_id] = o;
    }
    saveOverridesLocal(domain, remote);
    return remote;
  } catch {
    return null;
  }
}

export function setOverride(domain: Domain, id: string, patch: Override) {
  const map = loadOverrides(domain);
  const next: Override = { ...map[id], ...patch };
  if (next.label === "") delete next.label;
  if (next.detail === "") delete next.detail;
  if (!next.hidden && !next.label && !next.detail) {
    delete map[id];
  } else {
    map[id] = next;
  }
  saveOverrides(domain, map);
}

export function resetOverride(domain: Domain, id: string) {
  const map = loadOverrides(domain);
  delete map[id];
  saveOverrides(domain, map);
}

export function resetDomain(domain: Domain) {
  saveOverrides(domain, {});
}

export interface Customizable {
  id: string;
  label: string;
  detail?: string;
}

export function applyOverrides<T extends Customizable>(items: T[], overrides: OverrideMap): T[] {
  return items
    .filter((i) => !overrides[i.id]?.hidden)
    .map((i) => {
      const o = overrides[i.id];
      if (!o) return i;
      return { ...i, label: o.label ?? i.label, detail: o.detail ?? i.detail };
    });
}
