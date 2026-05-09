# Dawnstar demo brainstorming

## Goal
Share the current `dawnstar` homelab/router setup with others in a way that:
- lets them evaluate it without first installing NixOS on bare metal
- preserves the real value of the system: router + DNS + firewall + reverse proxy + service publishing
- naturally leads interested users toward adopting NixOS itself for real deployments

## Key conclusion
A VM-first demo is the best fit.

Users should be able to:
1. boot a VM/appliance version of `dawnstar`
2. explore/test the integrated homelab/router behavior
3. later move to NixOS proper if they want to run it for real

We are **not** trying to make the whole setup distro-agnostic or portable to non-NixOS production hosts.

## Why this fits the current repo
The current `dawnstar` config is mostly a full NixOS appliance definition, not just app config.

It includes:
- router/LAN bridge setup
- DHCP + dnsmasq DNS
- nftables firewall + NAT
- WireGuard
- nginx reverse proxy + ACME
- service registry / DNS publishing model
- Home Assistant, MQTT, Matter, PostgreSQL, ttyd, MiniDLNA
- machine-specific NICs, IPs, peers, leases, and secrets

That means the cleanest way to share it faithfully is as a VM image/profile.

## Proposed sharing model
### 1. VM demo for evaluation
Create a VM-oriented host/profile such as:
- `hosts/dawnstar-vm/`
- or `hosts/dawnstar-demo/`

This variant should preserve the architecture but avoid coupling to real infra.

### 2. NixOS for real adoption
If users like the demo, the expected next step is:
- install NixOS
- use this flake
- customize host-specific values

This keeps the repo NixOS-native and avoids weakening the design.

## What the demo variant should likely change
Compared to production `hosts/dawnstar/`, a demo profile may need to:
- use VM-friendly NIC names
- use safe/default LAN + upstream networks
- disable or stub real secrets
- disable Cloudflare DNS sync by default
- disable ACME by default, or replace with self-signed/local-only behavior
- avoid real VPS/WireGuard peer dependencies unless explicitly configured
- optionally include fake/example services and domains

## What should stay intact in the demo
The main selling points should remain visible:
- modular NixOS structure
- router/firewall model
- LAN DNS publishing
- reverse proxy/service registration flow
- access policy model (`lan`, `lan+vpn`, `public`)
- overall host composition through the flake

## Candidate deliverables
- `hosts/dawnstar-vm/`
- a buildable VM output via flake/NixOS VM build
- documentation for running the VM locally
- documentation for migrating from the demo to real hardware

## Documentation ideas
Potential docs to add later:
- `docs/architecture.md`
- `docs/try-in-vm.md`
- `docs/adopt-on-nixos.md`

## Migration story to document
Once someone wants to use it for real, they will need to replace/demo-adjust:
- NIC names
- LAN/upstream CIDRs
- DHCP leases
- DNS domain
- WireGuard keys and peers
- Cloudflare/secrets
- any hardware-specific modules

## Non-goals
- supporting arbitrary non-NixOS production installs
- translating the whole stack into Docker Compose as the primary distribution model
- hiding that the intended real deployment target is NixOS

## Summary
Recommended positioning:

> Try it as a VM with low commitment. If you want to actually run it as designed, install NixOS and use the flake.
