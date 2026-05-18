# Trusted service action schemas

Current v1alpha1 machine-readable schemas:
- `service-action-registry-v1alpha1.schema.json`

These cover the initial typed registry for trusted service actions:
- bounded per-service operational tools
- internal secret use without exposing plaintext to AI
- typed input/output contracts, auth scope, confirmation policy, and audit fields
- conditional runner requirements for `service-http`, `control-plane-handler`, and `cli`
- constrained upstream path templates for future runner allowlists

Still pending in later slices:
- authoritative action registry repo wiring
- action runner implementation
- control-plane/MCP execution path
- end-to-end audit persistence and auth hardening
