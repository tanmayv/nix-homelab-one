# MCP + Nix rollback homelab architecture — preliminary patent comparison

> Preliminary technical comparison only. This is not legal advice and is not a patentability, freedom-to-operate, validity, or infringement opinion. Google Patents full pages/claims were temporarily unavailable during this review, so this note is based on the titles/abstracts captured from Google Patents plus the current `nix-homelab-one` architecture.

## Compared references

### US12541342B1

**Title:** Platform for automated infrastructure-as-code generation and deployment using multi-agent architecture

**Captured abstract gist:** Systems and methods for automated generation, validation, and deployment of infrastructure-as-code using a multi-agent AI/ML architecture. An extraction agent parses multimodal artifacts such as diagrams/configuration data to derive infrastructure parameters. A coding agent generates IaC units. A validation agent determines syntactic/semantic compliance and classifies generated IaC as executable or non-executable. A deployment agent transmits executable IaC to target computing environments and manages automated deployment.

### CN120653465A

**Title:** Task execution method, device and system based on model context protocol

**Captured abstract gist:** MCP-based task execution. In response to a task request related to a target object, the system determines tool-related information from object attributes in an MCP service, sends that tool information to a large-model endpoint, receives target-related information determined by the model, and uses MCP services/tooling to complete task execution.

## Local architecture being compared

The `nix-homelab-one` design combines:

- an MCP-facing AI/operator interface;
- separate read-only and write-capable MCP facades;
- bounded tools instead of shell/SSH/root access;
- typed extension proposal and validation requests;
- control-plane policy checks as the authoritative backend;
- Nix/NixOS declarative configuration and immutable system generations;
- deployd candidate activation, health verification, rollback timer, and operator confirmation;
- metadata-only secret handling;
- LAN/VPN-limited exposure until auth/scopes are implemented.

The distinctive product objective is safe homelab operations through MCP without granting AI broad host power.

## Similarities with US12541342B1

Both approaches involve AI-assisted infrastructure operations:

- AI participates in creating or shaping infrastructure configuration.
- Infrastructure changes are represented as declarative/configuration artifacts rather than ad-hoc manual commands.
- There is a validation step before deployment.
- A deployment component applies accepted infrastructure changes to target environments.
- The workflow separates at least conceptual roles: proposal/generation, validation, and deployment.

## Differences from US12541342B1

Important differences in the homelab architecture:

- **Primary focus:** US12541342B1 appears focused on automated IaC generation/deployment from artifacts. The homelab architecture focuses on safe remote operations through bounded MCP tools and Nix rollback semantics.
- **MCP boundary:** The local design uses MCP as the external AI-facing contract. The captured US12541342B1 abstract does not mention MCP.
- **No broad AI deployment power:** The local design intentionally avoids giving AI arbitrary shell, SSH, file mutation, or raw deploy access.
- **Typed request surface:** The write path is constrained to typed extension requests and request-scoped deploy operations, not general IaC generation/deployment.
- **Nix generation model:** The local design relies on immutable NixOS system generations, candidate activation, rollback deadlines, and stable generation promotion.
- **Operator confirmation:** Deployment is candidate-first and requires explicit confirmation/rollback after health checks; the captured abstract describes automated deployment more generally.
- **Secrets model:** The local design is metadata-only for secrets and rejects token/path-like values in AI-facing surfaces.
- **Homelab scope:** The local design targets personal/managed homelab hosts with LAN/VPN publishing policy, rather than broad cloud/IaC target environments.

## Similarities with CN120653465A

Both approaches involve MCP-mediated task execution:

- A model uses MCP-exposed tool information to decide what operations can be performed.
- Tool invocation is mediated through an MCP service rather than embedded directly in the model.
- The system maps task requests to available tools/capabilities.
- The MCP service acts as an adapter between the model and backend operations.

## Differences from CN120653465A

Important differences in the homelab architecture:

- **Domain specificity:** CN120653465A appears to cover general MCP task execution. The local design is specific to homelab/infrastructure operations.
- **Deployment safety lifecycle:** The local design adds deployd candidate lifecycle, health verification, rollback timer, and operator confirmation.
- **Declarative Nix backend:** The local design lowers requests into Nix/NixOS-managed state and immutable system generations.
- **No direct arbitrary tool execution:** The local MCP write facade only exposes a small set of bounded extension tools. It deliberately excludes shell, SSH, restart, switch, arbitrary file writes, broad logs, and secret access.
- **Separate read/write facades:** The local architecture separates read-only observability from write-capable extension proposal/deploy request tooling.
- **Policy enforcement backend:** Control-plane APIs remain authoritative; MCP is a thin adapter, not the policy engine.
- **Secret redaction/rejection:** The local architecture includes explicit recursive rejection/no-echo behavior for secret-like keys, values, runtime paths, bearer tokens, and authorization data.

## Where the approaches overlap most

The strongest overlap with prior art is broad, not narrow:

- AI-assisted infrastructure operation.
- AI/tool-server interactions.
- Validation before deployment.
- Use of MCP to expose tools to a model.
- Automated or semi-automated deployment workflows.

These points are likely not unique by themselves.

## Where the homelab approach appears most distinct

The more distinctive combination is:

1. MCP as an external AI/operator interface;
2. no shell/SSH/root/file-write authority exposed to AI;
3. bounded typed extension proposal APIs;
4. control-plane-mediated policy and validation;
5. Nix/NixOS immutable generation deployment;
6. candidate activation with health checks;
7. rollback timer and stable generation tracking;
8. explicit operator confirmation/rollback gate;
9. metadata-only secret model;
10. separate read-only and write-capable MCP facades with LAN/VPN/auth-scope roadmap.

A possible claim/differentiation angle, if ever explored with counsel, would be the **specific safety architecture for AI-mediated infrastructure operations using MCP plus immutable Nix generations and deployd rollback lifecycle**, not merely “AI manages infrastructure” or “MCP calls tools.”

## Caveats / follow-up needed

For a serious comparison, review full claims and specifications, especially:

- independent claims of US12541342B1;
- independent claims of CN120653465A;
- any dependent claims mentioning validation, rollback, permissions, task execution, or deployment agents;
- prosecution history and family members;
- non-patent prior art around NixOps, NixOS rollback, Kubernetes GitOps, Argo CD rollback, Terraform Cloud policy checks, and MCP tool security.

Until that is done, treat this as a high-level technical landscape note only.
