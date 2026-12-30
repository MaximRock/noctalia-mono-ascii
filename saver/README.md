# maximrock/saver — Night board

Part of [noctalia-mono-ascii](../README.md) — mono-ascii widgets for the Noctalia shell.

A mono-ascii night board in two forms: a fullscreen idle saver shown after inactivity and a
large desktop widget card with the same block clock, day/hour rulers and footer. Both are
entries of one plugin, so you can enable the plugin and use only the card, only the saver,
or both.

- Entries:
  - `watch` (`service`, `service.luau`) — watches idle time and shows/hides `board`;
  - `board` (`layer`, `board.luau`) — fullscreen saver on all outputs (full id
    `maximrock/saver:board`);
  - `card` (`desktop_widget`, `card.luau`) — desktop card (full id `maximrock/saver:card`).
- Family: `anim` · tags: `service`, `animation`, `fun`
- `plugin_api = 36` · license MIT · translations: en, ru
- Dependencies: none (system info comes from `noctalia.systemStats()`, `/proc/uptime` and
  `readlink` for the NixOS generation).

## Screenshots

| Saver (fullscreen) | Desktop card |
|---|---|
| ![Night board saver](../screenshots/saver.png) | ![Night board card](../screenshots/saver-card.png) |

## Layout

- Header: left `[ NOCTALIA // NIGHT BOARD ]`, right `[ TUE 29.12.2026 · WEEK 53 ]`
  (weekday, date, ISO week); the card uses the compact `[ SAVER // NIGHT BOARD ]` header
  with the same date/week tag.
- Clock: 24-hour `HH:MM` in 5×7 block digits (`█`); the colon blinks once per second while
  `animate = true`.
- `DAY`: 72 cells, 20 minutes each, with `00 03 06 09 12 15 18 21` tick labels.
- `HOUR`: 60 cells, one minute each.
- Footer: `NIXOS <gen> · UP <uptime> · CPU <n>% · RAM <n.n>G · NET <rate>` on the left and
  `MIDNIGHT IN HH:MM` on the right; `show_stats = false` hides the left part.
- Fullscreen saver adds the bottom hint `▌ move pointer or press any key to wake`.
- The card is wider than the other cards by default (`width = 560`, about 464 px tall);
  the saver scales its fonts from the output height/width. The card has no click action.

### Animation

While `animate = true`, a three-cell night-tide tail (`accent` at 0.55, 0.30 and 0.12 alpha)
moves one cell per second through the elapsed cells of both `DAY` and `HOUR`. The current
cell pulses between full `accent` and `accent/0.55` on odd seconds, the colon blinks, and the
fullscreen hint cursor blinks. With `animate = false` everything is static. Both entries
share the same timing and sync to local seconds; neither uses a frame tick.

### Idle behavior

`watch` uses `noctalia.idle.watch(timeout_min * 60, ...)`: after the configured idle time it
calls `noctalia.layer.show("board")`, and hides the layer on the next input. Idle inhibitors
(video playback, caffeine, D-Bus ScreenSaver inhibitors) are honored by default. The layer is
above normal windows (`layer = "overlay"`) but below lock surfaces, so a lockscreen would
cover it. The layer takes keyboard focus exclusively and is not click-through, so the first
key/pointer event is swallowed and wakes the saver.

> Note: in this repository's `.dotfiles` the previous idle saver was Noctalia's `matrix`
> behavior (`foot -e neo`, 120 s). When enabling `maximrock/saver`, disable/remove
> `[idle.behavior.matrix]` from the Noctalia config (or its runtime state) and set
> `timeout_min = 2` if you want the same delay.

## Settings

All settings are plugin-level (`[plugin_settings."maximrock/saver"]` or Settings → Plugins).
The fullscreen saver uses `font`, `accent`, `timeout_min`, `show_stats`, `animate`; the card
also uses `transparency`, `width`, `radius`, `min_height`, `justify`.

| Key | Type | Default | Description |
|---|---|---|---|
| `font` | string | `FiraCode Nerd Font Mono` | Monospace font. |
| `accent` | string | `primary` | Accent: `primary`, `#rrggbb` or `#rrggbbaa`. |
| `transparency` | int 0..100 | `30` | Card background transparency (0 = solid black, 100 = transparent). |
| `width` | int 420..2000 | `560` | Card width in px; ignored by the saver. |
| `radius` | int 0..128 | `16` | Card corner radius. |
| `min_height` | int 0..4000 | `0` | Minimum card height (0 = auto). |
| `justify` | string | `""` | Card content justification (`start`, `center`, `end`, ...). |
| `timeout_min` | int 0..240 | `10` | Idle minutes before the saver appears; `0` disables the saver (card only). |
| `show_stats` | bool | `true` | Show the system stats part of the footer (both forms). |
| `animate` | bool | `true` | Animate wave, marker pulse, colon and cursor (both forms). |

## Example

```toml
[plugin_settings."maximrock/saver"]
timeout_min = 2
width = 560
radius = 0
transparency = 0
show_stats = true
animate = true

# Optional desktop card (the saver works without it):
[desktop_widgets.widget.saver_card]
type = "maximrock/saver:card"
output = "HDMI-A-5"
cx = 960.0
cy = 540.0
```

Enable the plugin:

```sh
noctalia msg plugins enable maximrock/saver
```

The saver appears automatically after `timeout_min` minutes of inactivity; the card is placed
through the desktop widgets editor or the `[desktop_widgets]` section above.
