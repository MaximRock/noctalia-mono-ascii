# maximrock/cpu — CPU usage

Part of [noctalia-mono-ascii](../README.md) — mono-ascii desktop widgets for the Noctalia shell.

CPU card in a monospaced TUI style: load bar (segment or ASCII), footer with temperature / frequency /
load average, and a per-core breakdown on click (sparkline, bars, or off).

- Entry: `usage` (`desktop.luau`), full id `maximrock/cpu:usage`
- Family: `system` · tags: `desktop`, `system`, `utility`
- `plugin_api = 22` · license MIT · translations: en, ru
- **Click** toggles overview ↔ per-core breakdown.

## Screenshot

![maximrock/cpu overview](../screenshots/cpu-overview.png)

## Settings

Common appearance settings (`font`, `accent`, `transparency`, `bar`, `glyphs`, `width`, `radius`,
`segments`, `ascii_cells`, `min_height`, `justify`) are documented in the
[main README](../README.md#common-settings-all-system-plugins).

| Key | Type | Default | Description |
|---|---|---|---|
| `update_ms` | int 500..300000 | `2000` | Update interval in milliseconds. |
| `show_temp` | bool | `true` | Show CPU temperature in the footer and breakdown. |
| `show_freq` | bool | `true` | Show CPU frequency in the footer and breakdown. |
| `show_load` | bool | `true` | Show load average in the breakdown. |
| `cores` | select | `sparkline` | Per-core display in the breakdown: `sparkline`, `bars`, `off`. |
| `model` | string | `""` | CPU model override (empty = auto from `/proc/cpuinfo`). |

## Example

```toml
[plugin_settings."maximrock/cpu"]
update_ms = 1000
cores = "bars"
transparency = 20
```

```toml
[desktop_widgets.widget.mono_cpu]
type = "maximrock/cpu:usage"
output = "DP-1"
cx = 300.0
cy = 300.0
```
