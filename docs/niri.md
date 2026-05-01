# Niri configuration (via `sodiboo/niri-flake`)

This repo uses `sodiboo/niri-flake` to:

- Provide `programs.niri.settings` (Nix-native niri config with build-time validation)
- Provide `config.lib.niri.actions` helpers for keybind actions
- Keep niri + xwayland-satellite packages up-to-date via an overlay

## Where configuration lives

- System-level enablement: `hosts/dawnstar/default.nix`
  - `programs.niri.enable = true;`
  - `services.greetd` starts `niri-session`
- User-level configuration (recommended): `hosts/dawnstar/home-manager.nix`
  - `home-manager.users.tanmay.programs.niri.settings = { ... };`

`niri-flake` generates `~/.config/niri/config.kdl` from `programs.niri.settings` (or from `programs.niri.config` if you set that directly).

## Example: app launcher on Alt+d

`hosts/dawnstar/home-manager.nix` binds `Alt+D` to spawn `fuzzel`:

- `programs.niri.settings.binds."Alt+D".action = spawn "fuzzel";`

## Changing niri settings

Edit `hosts/dawnstar/home-manager.nix`:

```nix
home-manager.users.tanmay = { config, ... }: {
  programs.niri.settings = with config.lib.niri.actions; {
    input.keyboard.xkb.layout = "us";
    binds."Alt+D".action = spawn "fuzzel";
  };
};
```

Then validate:

- `nix flake check`
- (on the machine) `sudo nixos-rebuild test --flake .#dawnstar`

## Notes

- `programs.niri.settings` is tied to the niri versions shipped by `niri-flake`; prefer using the overlay/module from this repo rather than nixpkgs' niri when using `settings`.
