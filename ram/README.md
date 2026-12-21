# maximrock/ram — RAM usage

Part of [noctalia-mono-ascii](../README.md) — mono-ascii desktop widgets for the Noctalia shell.

Memory card in a monospaced TUI style: usage bar, used / free / total values, optional swap row, and
a compact single-line footer.

- Entry: `usage` (`desktop.luau`), full id `maximrock/ram:usage`
- Family: `system` · tags: `desktop`, `system`, `utility`
- `plugin_api = 22` · license MIT · translations: en, ru
- **Click** toggles overview ↔ detailed rows.

## Screenshot

![maximrock/ram overview](../screenshots/ram-overview.png)

## Settings

Common appearance settings (`font`, `accent`, `transparency`, `bar`, `glyphs`, `width`, `radius`,
`segments`, `ascii_cells`, `min_height`, `justify`) are documented in the
[main README](../README.md#common-settings-all-system-plugins).

| Key | Type | Default | Description |
|---|---|---|---|
| `update_ms` | int 500..300000 | `2000` | Update interval in milliseconds. |
| `show_swap` | bool | `true` | Show swap usage in the detailed view. |
| `model` | string | `""` | RAM model override (empty = hidden). |

## Example

```toml
[plugin_settings."maximrock/ram"]
show_swap = false
bar = "ascii"
glyphs = "dots"
```

```toml
[desktop_widgets.widget.mono_ram]
type = "maximrock/ram:usage"
output = "DP-1"
cx = 600.0
cy = 300.0
```
