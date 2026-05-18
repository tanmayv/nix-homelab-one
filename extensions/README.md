# Extension authoritative data

Authoritative v1 repo paths:
- `sources.json` — approved extension source registry
- `instances/*.json` — extension instance configs
- `packs/*/metadata.json` — approved pack metadata
- `ir/*.json` — rendered Extension IR documents

These files are intended to become the repo-backed source of truth used by validation and later lowering slices.

Authoritative lowering currently requires both:
- host-local `homelab.extensionsPrototype.enable = true`
- `instance.enabled = true` for the selected authoritative instance
