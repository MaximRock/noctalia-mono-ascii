# maximrock/net — Network traffic

Part of [noctalia-mono-ascii](../README.md) — mono-ascii desktop widgets for the Noctalia shell.

Network card in a monospaced TUI style. Overview mode shows download / upload rates and cumulative
traffic; clicking switches to dual **rate bars** with a decaying peak.

> **Note:** this plugin is a **desktop widget only** — the top bar keeps Noctalia's built-in
> `network` widget.

The rate is computed locally from `/proc/net/dev` deltas once per second, with a fallback to
Noctalia's `stats.net` for the first frame or when `/proc` is unreadable. The bar scale uses a
decaying peak (`peak = max(top, peak * 0.85, 1 KB/s)`) so a past burst never flattens current
traffic to zero, and any non-zero rate keeps at least one segment. The peak resets when the selected
interface changes.

- Entry: `usage` (`desktop.luau`), full id `maximrock/net:usage`
- Family: `system` · tags: `desktop`, `system`, `utility`
- `plugin_api = 22` · license MIT · translations: en, ru
- **Click** toggles overview ↔ rate bars.

## Screenshot

Overview mode (click to switch to rate bars):

![maximrock/net overview](../screenshots/net-overview.png)

## Settings

Common appearance settings (`font`, `accent`, `transparency`, `bar`, `glyphs`, `width`, `radius`,
`segments`, `ascii_cells`, `min_height`, `justify`) are documented in the
[main README](../README.md#common-settings-all-system-plugins).

| Key | Type | Default | Description |
|---|---|---|---|
| `update_ms` | int 500..300000 | `1000` | Update interval in ms (local `/proc/net/dev` delta). |
| `interface` | string | `""` | Interface to track (empty = auto: the busiest one, loopback excluded). |

## Example

```toml
[plugin_settings."maximrock/net"]
interface = "eth0"
bar = "ascii"
glyphs = "chars"
```

```toml
[desktop_widgets.widget.mono_net]
type = "maximrock/net:usage"
output = "DP-1"
cx = 300.0
cy = 460.0
```
