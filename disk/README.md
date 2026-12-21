# maximrock/disk — Disk usage

Part of [noctalia-mono-ascii](../README.md) — mono-ascii desktop widgets for the Noctalia shell.

Filesystem card in a monospaced TUI style: usage bar for the configured mount point, used / free /
total values, device model, and a compact single-line footer.

- Entry: `usage` (`desktop.luau`), full id `maximrock/disk:usage`
- Family: `system` · tags: `desktop`, `system`, `utility`
- `plugin_api = 22` · license MIT · translations: en, ru
- **Click** toggles overview ↔ detailed rows.

## Screenshot

![maximrock/disk overview](../screenshots/disk-overview.png)

## Settings

Common appearance settings (`font`, `accent`, `transparency`, `bar`, `glyphs`, `width`, `radius`,
`segments`, `ascii_cells`, `min_height`, `justify`) are documented in the
[main README](../README.md#common-settings-all-system-plugins).

| Key | Type | Default | Description |
|---|---|---|---|
| `update_ms` | int 500..300000 | `10000` | Update interval in milliseconds. |
| `path` | string | `/` | Mount point to track (absolute path or `~/...`). |
| `model` | string | `""` | Device model override (empty = auto from sysfs). |

## Example

```toml
[plugin_settings."maximrock/disk"]
path = "/home"
update_ms = 5000
```

```toml
[desktop_widgets.widget.mono_disk]
type = "maximrock/disk:usage"
output = "DP-1"
cx = 600.0
cy = 300.0
```
