# maximrock/clock — Day-ruler clock

Part of [noctalia-mono-ascii](../README.md) — mono-ascii desktop widgets for the Noctalia shell.

Clock card in a monospaced TUI style. Instead of large ASCII digits it shows the time as a
**day ruler**: a 24-cell bar for the hours of the day and a 30-cell bar for the minutes of the
current hour, with the exact time above and the date and countdown to midnight below.

- Entry: `time` (`desktop.luau`), full id `maximrock/clock:time`
- Family: `info` · tags: `desktop`, `info`, `utility`
- `plugin_api = 22` · license MIT · translations: en, ru
- The card is informational; it has no click action.

## Screenshot

![maximrock/clock overview](../screenshots/clock-overview.png)

## Layout

- header `[TIME // DAY] [MON]` — weekday comes from the local date
- large `HH:MM` time (or `HH:MM:SS` with `show_seconds`, `H:MM AM/PM` with `use_24h = false`);
  the colon blinks once per second while `animate = true`
- `DAY` bar — 24 cells, one hour each: past hours in `on_surface`, current hour in the accent
  color, future hours dimmed
- `HOUR` bar — 30 cells, two minutes each: elapsed two-minute buckets, current bucket in the
  accent color, remaining buckets dimmed
- footer — `DD.MM.YYYY · HH:MM LEFT` (time until midnight); with `show_date = false` only the
  countdown is shown

With `animate = true` a soft accent wave (`accent` at 45% opacity) travels through the elapsed cells
of both bars, one cell per second, wrapping at the current marker; the current hour/2-minute marker
pulses between full accent and 55% accent, and the colon blinks in the same second tick. With
`animate = false` all three stay static.

The bars use the `blocks` glyph bank (`█` / `░`). The card updates on second boundaries
(`desktopWidget.setWantsSecondTicks(true)`), so the clock stays in sync and the colon blinks
without frame-tick overhead.

## Settings

Common appearance settings (`font`, `accent`, `transparency`, `width`, `radius`, `min_height`,
`justify`) are documented in the [main README](../README.md#common-settings-all-system-plugins).

| Key | Type | Default | Description |
|---|---|---|---|
| `show_date` | bool | `true` | Show the date next to the countdown to midnight. |
| `show_seconds` | bool | `false` | Show seconds in the large time (`HH:MM:SS`). |
| `use_24h` | bool | `true` | Use 24-hour time; off switches to 12-hour `AM`/`PM`. |
| `animate` | bool | `true` | Blink the colon every second. |

## Example

```toml
[plugin_settings."maximrock/clock"]
show_date = true
show_seconds = false
use_24h = true
animate = true
```

```toml
[desktop_widgets.widget.mono_clock]
type = "maximrock/clock:time"
output = "DP-1"
cx = 300.0
cy = 620.0
```
