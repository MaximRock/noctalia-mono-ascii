# maximrock/system — System usage

Part of [noctalia-mono-ascii](../README.md) — mono-ascii desktop widgets for the Noctalia shell.

Telemetry summary card in a monospaced TUI style: configurable rows for CPU / RAM / DSK / GPU / SWP,
plus load average, network, free disk space and uptime in the detailed view.

- Entry: `usage` (`desktop.luau`), full id `maximrock/system:usage`
- Family: `system` · tags: `desktop`, `system`, `utility`
- `plugin_api = 46` (enables GPU monitoring via `noctalia.setGpuMonitoring` when `gpu` is in `rows`
  and releases it on exit) · license MIT · translations: en, ru
- **Click** toggles overview ↔ detailed rows.

## Screenshot

![maximrock/system overview](../screenshots/system-overview.png)

## Settings

Common appearance settings (`font`, `accent`, `transparency`, `bar`, `glyphs`, `width`, `radius`,
`segments`, `ascii_cells`, `min_height`, `justify`) are documented in the
[main README](../README.md#common-settings-all-system-plugins).

| Key | Type | Default | Description |
|---|---|---|---|
| `update_ms` | int 500..300000 | `3000` | Update interval in milliseconds. |
| `disk_path` | string | `/` | Mount point for the DSK row and the free-space metric. |
| `rows` | string list | `["cpu", "ram", "disk", "gpu"]` | Order and composition of overview rows (from `cpu`, `ram`, `disk`, `gpu`, `swap`). |
| `show_uptime` | bool | `true` | Show uptime in the detailed view. |
| `show_net` | bool | `true` | Show network throughput in the detailed view. |
| `show_load` | bool | `true` | Show load average in the detailed view. |

## Example

```toml
[plugin_settings."maximrock/system"]
rows = ["cpu", "ram", "swap", "gpu"]
disk_path = "/home"
update_ms = 2000
```

```toml
[desktop_widgets.widget.mono_system]
type = "maximrock/system:usage"
output = "DP-1"
cx = 300.0
cy = 620.0
```
