# maximrock/rain — Symbol rain

Part of [noctalia-mono-ascii](../README.md) — mono-ascii widgets for the Noctalia shell.

A separate symbol-rain plugin in two forms: a fullscreen idle saver (`service` + `layer`) and a
desktop rain card (`desktop_widget`). The saver can assemble a 7×9 block clock in its top-right
corner from falling glyphs; the card is pure rain (no clock).

- Entries:
  - `watch` (`service`, `service.luau`) — watches idle time and shows/hides `screen`;
  - `screen` (`layer`, `screen.luau`) — fullscreen rain layer on all outputs
    (`maximrock/rain:screen`);
  - `card` (`desktop_widget`, `card.luau`) — desktop rain card (`maximrock/rain:card`).
- Family: `anim` · tags: `service`, `animation`, `fun`
- `plugin_api = 36` · license MIT · translations: en, ru
- Dependencies: none.

## Screenshots

| Fullscreen saver | Desktop card |
|---|---|
| ![Symbol rain screen](../screenshots/rain-screen.png) | ![Symbol rain card](../screenshots/rain-card.png) |

## Layout and animation

- **Rain:** columns of falling glyphs; each drop has a bright head and a dim tail, characters mutate
  deterministically while falling. Rows are built as colour runs, so only a few labels per row are
  created; rendering runs at `fps` (default 6) via frame ticks and does no work when `animate = false`.
- **Clock (saver only):** a 7×9 dot-matrix `HH:MM` in the top-right corner, with a localised date row
  `[ TUE 29.12.2026 · WEEK 53 ]` below it. On show and when a digit changes on a minute tick, the
  affected digits dissolve into falling glyphs and assemble top-to-bottom over ~0.9 s; unchanged
  digits stay solid. Colon blinks each second. The clock sits in its own column beside the top rain
  rows so its alignment never depends on fallback glyph widths.
- **Card:** a pure rain grid inside `mono.card` with an optional header `[ RAIN // MATRIX ] [ 6 FPS ]`.
  Width controls the number of columns; rows scale from width (about 320×252 px by default).

### Alphabets and filters

`rain_alphabet` selects the glyph pool:

- `classic` — half-width katakana + Latin + digits/punctuation (classic Matrix mix);
- `japanese` — hiragana and katakana (full-width two-cell grid);
- `chinese` — common hanzi (full-width two-cell grid);
- `latin`, `russian` — letters + digits/punctuation;
- `terminal` — ASCII symbols, brackets, digits and `░▒▓│─┌┐└┘├┤┬┴┼`;
- `mixed` — union of all pools (two-cell grid).

`rain_glyphs` filters the chosen pool: `letters`, `symbols` or `all`. For `terminal` in `letters`
mode the Latin alphabet is used so the rain is never empty.

### Colours

`rain_color = "classic"` uses phosphor green: heads `#d8ffe0`, trail `#39ff14` and its dim variant;
the clock blocks are `#d8ffe0`, the blinking colon `#39ff14`, the date `#39ff14/0.55`.
`rain_color = "accent"` uses `view.accent` (the theme/wallpaper accent) with the same hierarchy.

## Settings

All settings are plugin-level (`[plugin_settings."maximrock/rain"]` or Settings → Plugins).
`font`, `accent`, `transparency`, `width`, `radius`, `min_height`, `justify` are the usual card
appearance settings; the saver uses `font`, `accent`, `timeout_min`, `animate`, `fps`, `show_clock`,
`rain_*` and ignores card sizes.

| Key | Type | Default | Description |
|---|---|---|---|
| `font` | string | `FiraCode Nerd Font Mono` | Monospace font for rain glyphs (CJK falls back to Noto CJK when installed). |
| `accent` | string | `primary` | Accent used when `rain_color = "accent"`: `primary`, `#rrggbb` or `#rrggbbaa`. |
| `transparency` | int 0..100 | `30` | Card background transparency (0 = solid black, 100 = transparent). |
| `width` | int 160..2000 | `320` | Card width in px; ignored by the saver. |
| `radius` | int 0..128 | `16` | Card corner radius. |
| `min_height` | int 0..4000 | `0` | Minimum card height (0 = auto). |
| `justify` | string | `""` | Card content justification (`start`, `center`, `end`, ...). |
| `timeout_min` | int 0..240 | `10` | Idle minutes before the saver appears; **0 = card only, no saver**. |
| `animate` | bool | `true` | Animate rain and clock assembly; off = static frame. |
| `fps` | int 1..30 | `6` | Rain animation frame rate. |
| `show_clock` | bool | `true` | Show the assembling clock in the saver's top-right corner (never on the card). |
| `show_header` | bool | `true` | Show the card header bar. |
| `rain_alphabet` | select | `classic` | `classic`, `japanese`, `chinese`, `latin`, `russian`, `terminal`, `mixed`. |
| `rain_glyphs` | select | `all` | `letters`, `symbols` or `all`. |
| `rain_color` | select | `classic` | `classic` phosphor green or `accent` from the theme. |

## Example

```toml
[plugin_settings."maximrock/rain"]
timeout_min = 2
rain_alphabet = "classic"
rain_glyphs = "all"
rain_color = "classic"
fps = 6
show_clock = true
width = 320
radius = 0
transparency = 0

# Optional desktop card:
[desktop_widgets.widget.rain_card]
type = "maximrock/rain:card"
output = "HDMI-A-5"
cx = 960.0
cy = 840.0
```

Enable the plugin:

```sh
noctalia msg plugins enable maximrock/rain
```

The saver starts after `timeout_min` minutes of inactivity and hides on any pointer/key input; idle
inhibitors are honored. Lock surfaces sit above the layer. If both `saver` and `rain` are enabled,
set `timeout_min = 0` on the one whose fullscreen saver you do not want (its card keeps working).
