# maximrock/nixos — NixOS generation

Part of [noctalia-mono-ascii](../README.md) — mono-ascii desktop widgets for the Noctalia shell.

NixOS system card in a monospaced TUI style: current generation and age since the last rebuild,
`/nix/store` size, NixOS version and kernel, `/nix` filesystem usage, and a reboot-pending warning.

- Entry: `usage` (`desktop.luau`), full id `maximrock/nixos:usage`
- Family: `system` · tags: `desktop`, `system`, `utility`
- `plugin_api = 24` · license MIT · translations: en, ru
- **Click** toggles overview ↔ detailed view.

## Overview

- `GEN` — current generation number and age since the last rebuild/switch
- `STORE` — `/nix/store` disk usage (measured asynchronously with `du`, cached in `pluginDataDir()/cache.json`)
- filesystem usage bar for `/nix` and free space
- footer with NixOS version and running kernel
- `REBOOT NEEDED` when `/run/current-system` differs from `/run/booted-system`

## Detailed view

- `GEN` — generation and number of kept `system-*-link` generations
- `REBUILT` — local date and time of the last rebuild/switch
- `STORE` — store size and number of store paths
- `CLOSURE` — current system closure size from `nix path-info --closure-size`
- `NIXOS` / `KERNEL` — system version and kernel
- `BOOT` — `CURRENT` or `REBOOT NEEDED`
- `FS` — used / total and percentage for the filesystem holding `/nix/store`

The card reads `readlink /nix/var/nix/profiles/system` and the generation symlink mtime with
`stat -c %Y` via direct-argv `noctalia.runAsync` calls. Store scans are throttled and persisted, and
are forced again when the generation changes. On non-NixOS systems the card shows `NO DATA`.

## Settings

Common appearance settings (`font`, `accent`, `transparency`, `bar`, `glyphs`, `width`, `radius`,
`segments`, `ascii_cells`, `min_height`, `justify`) are documented in the
[main README](../README.md#common-settings-all-system-plugins).

| Key | Type | Default | Description |
|---|---|---|---|
| `update_ms` | int 500..300000 | `30000` | How often generation and rebuild metadata are refreshed. |
| `store_refresh_ms` | int 10000..3600000 | `300000` | How often `/nix/store` size is rescanned with `du` (cached between scans). |
| `show_version` | bool | `true` | Show the current NixOS version in the footer and detailed view. |
| `show_kernel` | bool | `true` | Show the running kernel version in the footer and detailed view. |
| `show_closure` | bool | `true` | Show the current system closure size from `nix path-info` in the detailed view. |
| `show_fs` | bool | `true` | Show the `/nix` filesystem usage bar and free space. |

## Example

```toml
[plugin_settings."maximrock/nixos"]
update_ms = 30000
store_refresh_ms = 300000
show_version = true
show_kernel = true
show_closure = true
show_fs = true
```

```toml
[desktop_widgets.widget.mono_nixos]
type = "maximrock/nixos:usage"
output = "DP-1"
cx = 600.0
cy = 420.0
```
