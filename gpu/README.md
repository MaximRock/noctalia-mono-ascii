# maximrock/gpu — GPU usage

Part of [noctalia-mono-ascii](../README.md) — mono-ascii desktop widgets for the Noctalia shell.

GPU card in a monospaced TUI style: load bar, footer with temperature and VRAM, an auto-detected GPU
model line (same place as the CPU model), and a detailed breakdown on click (usage / temp / VRAM).
Requires **plugin API 46**: the widget enables GPU monitoring with `noctalia.setGpuMonitoring` and
releases it on exit. When no GPU sensor reports values, the card shows `NO GPU SENSOR`.

The model is read from sysfs/udev (`/sys/class/drm/card*/device/uevent` and
`/run/udev/data/+pci:<slot>`), preferring the discrete card with VRAM when several GPUs are present;
if udev data is unavailable it falls back to `/proc/driver/nvidia/gpus/*/information` and then to a
vendor/driver label (`AMD GPU (amdgpu)`, `Intel GPU (i915)`, …). Set `model` to override it.

- Entry: `usage` (`desktop.luau`), full id `maximrock/gpu:usage`
- Family: `system` · tags: `desktop`, `system`, `utility`
- `plugin_api = 46` · license MIT · translations: en, ru
- **Click** toggles overview ↔ breakdown.

## Screenshot

![maximrock/gpu overview](../screenshots/gpu-overview.png)

## Settings

Common appearance settings (`font`, `accent`, `transparency`, `bar`, `glyphs`, `width`, `radius`,
`segments`, `ascii_cells`, `min_height`, `justify`) are documented in the
[main README](../README.md#common-settings-all-system-plugins).

| Key | Type | Default | Description |
|---|---|---|---|
| `update_ms` | int 500..300000 | `5000` | Update interval in milliseconds. |
| `show_temp` | bool | `true` | Show GPU temperature in the breakdown. |
| `show_vram` | bool | `true` | Show VRAM usage in the breakdown. |
| `model` | string | `""` | GPU model override (empty = auto-detect from sysfs/udev, with NVIDIA `/proc` and driver-label fallbacks). |

## Example

```toml
[plugin_settings."maximrock/gpu"]
update_ms = 2000
bar = "ascii"
```

```toml
[desktop_widgets.widget.mono_gpu]
type = "maximrock/gpu:usage"
output = "DP-1"
cx = 600.0
cy = 460.0
```
