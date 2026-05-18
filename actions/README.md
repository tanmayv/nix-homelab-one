# Trusted service action registry

Authoritative repo path for trusted service action metadata:
- `actions/registry.json`

This registry is for bounded operational tools that may use service credentials internally without exposing secrets to AI.

Action id convention:
- use a dot-namespaced id
- recommended shape: `<domain>.<service>.<action>`
- examples:
  - `media.nfc-music-proxy.list_tags`
  - `media.nfc-music-proxy.bind_tag`
  - `media.radarr.search_movie`

Later slices can wire this registry into:
- control-plane action handlers
- MCP tool exposure
- auth scopes, confirmation, and audit policy
