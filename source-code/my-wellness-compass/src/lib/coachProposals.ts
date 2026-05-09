// Apply Coach proposals to local customizations or to the profile via the API.
import { setOverride, loadOverrides, type Domain } from "@/lib/customizations";
import * as api from "@/lib/apiClient";
import { getAllPossibleTasks } from "@/lib/todoSuggestions";
import { getAllSkincareSteps } from "@/components/SkincareCard";
import { getAllSupplements } from "@/components/SupplementsCard";

export type ProposalKind =
  | "todo.hide"
  | "todo.rename"
  | "skincare.hide"
  | "skincare.rename"
  | "supplement.hide"
  | "supplement.rename"
  | "profile.update";

export interface CoachProposal {
  kind: ProposalKind;
  targetId?: string;
  label?: string;
  detail?: string;
  profileField?: string;
  profileValue?: unknown;
  summary: string;
  reason?: string;
}

const KIND_TO_DOMAIN: Record<string, Domain> = {
  todo: "todo",
  skincare: "skincare",
  supplement: "supplements",
};

function getCatalogIds(prefix: string): Set<string> {
  if (prefix === "todo") return new Set(getAllPossibleTasks().map((t) => t.id));
  if (prefix === "skincare") return new Set(getAllSkincareSteps().map((s) => s.id));
  if (prefix === "supplement") return new Set(getAllSupplements().map((s) => s.id));
  return new Set();
}

function resolveTargetId(prefix: string, rawId: string): string | null {
  const ids = getCatalogIds(prefix);
  if (ids.has(rawId)) return rawId;

  const items =
    prefix === "todo"
      ? getAllPossibleTasks()
      : prefix === "skincare"
        ? getAllSkincareSteps()
        : prefix === "supplement"
          ? getAllSupplements()
          : [];

  const norm = (s: string) => s.toLowerCase().replace(/[^a-z0-9]/g, "");
  const target = norm(rawId);

  for (const it of items) {
    if (norm(it.id) === target) return it.id;
  }
  for (const it of items) {
    if (norm(it.label) === target || norm(it.label).includes(target) || target.includes(norm(it.label))) {
      return it.id;
    }
  }
  return null;
}

export async function applyProposal(p: CoachProposal): Promise<{ ok: boolean; error?: string }> {
  try {
    if (p.kind === "profile.update") {
      if (!p.profileField) return { ok: false, error: "Missing profile field" };
      await api.updateProfile({ [p.profileField]: p.profileValue });
      return { ok: true };
    }

    const [prefix, action] = p.kind.split(".");
    const domain = KIND_TO_DOMAIN[prefix];
    if (!domain) return { ok: false, error: `Unsupported change type: ${p.kind}` };
    if (!p.targetId) return { ok: false, error: "Coach didn't specify which item to change" };

    const resolvedId = resolveTargetId(prefix, p.targetId);
    if (!resolvedId) {
      return {
        ok: false,
        error: `Couldn't find "${p.targetId}" in your ${prefix} list — it may already be hidden or named differently.`,
      };
    }

    if (action === "hide") {
      const overrides = loadOverrides(domain);
      if (overrides[resolvedId]?.hidden) {
        return { ok: true };
      }
      setOverride(domain, resolvedId, { hidden: true });
    } else if (action === "rename") {
      if (!p.label && !p.detail) {
        return { ok: false, error: "Coach didn't provide a new name" };
      }
      setOverride(domain, resolvedId, {
        label: p.label,
        detail: p.detail,
      });
    } else {
      return { ok: false, error: `Unknown action: ${action}` };
    }
    return { ok: true };
  } catch (e) {
    return { ok: false, error: e instanceof Error ? e.message : "Failed" };
  }
}
