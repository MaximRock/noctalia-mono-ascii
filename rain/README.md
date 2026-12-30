# maximrock/rain — Symbol rain

Part of [noctalia-mono-ascii](../README.md) — mono-ascii widgets for the Noctalia shell.

A separate classic Matrix symbol-rain plugin in two forms: a fullscreen idle saver (`service` +
`layer`) and a desktop rain card (`desktop_widget`). The saver assembles a 7×9 clock in the
bottom-right corner from falling halfwidth katakana symbols; the card is pure rain (no clock).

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

- **Classic rain:** dense streams in every column, modelled on `neo` (st3w/neo): uniform ~8
  rows/second, long trails (about a third to two-thirds of the screen) with short gaps, halfwidth
  katakana + Latin + digits/punctuation, and glyphs that mutate deterministically every ~0.33 s
  (the neo glitch cadence). A drop has a bright mint head `#aafff0`, a green body `#3aec8f` with
  subtle per-row shades, and a dark tail `#146b3a`.
- **Clock (saver only):** a 7×9 mosaic `HH:MM` in the bottom-right corner made from halfwidth
  katakana glyphs (never solid blocks), with a localised date row
  `[ TUE 29.12.2026 · WEEK 53 ]` below it. On show and when a digit changes on a minute tick, a
  stream of falling glyphs sweeps down each affected digit; as the stream passes, glyphs lock into
  the mask cells and the digit assembles top-to-bottom over ~1.3 s. Unchanged digits stay formed,
  the colon blinks each second, and `animate = false` shows everything settled at once.
- **Font and alignment:** the default font is `Noto Sans Mono CJK JP`, which has exact 0.5em
  halfwidth Latin/katakana/punctuation and 1em CJK widths, so every column lines up. `russian`
  and `terminal` automatically use `FiraCode Nerd Font Mono` (Noto's Cyrillic is proportional);
  `Noto Sans Mono CJK JP` is recommended if you override `font`.
- **Card:** a pure rain grid inside `mono.card` with an optional header `[ RAIN // MATRIX ] [ 6 FPS ]`.
  Width controls the number of columns; rows scale from width (about 320×262 px by default).

### Alphabets and filters

`rain_alphabet` selects the glyph pool:

- `classic` — halfwidth katakana + Latin upper/lower + digits/punctuation (the neo Matrix mix);
- `japanese` — hiragana and katakana (fullwidth grid);
- `chinese` — common hanzi (fullwidth grid);
- `latin`, `russian` — Latin/Cyrillic letters and punctuation;
- `terminal` — ASCII symbols, brackets, digits and `░▒▓│─┌┐└┘├┤┬┴┼`;
- `mixed` — union of all pools (wide grid, halfwidth glyphs padded to one cell).

`rain_glyphs` filters the chosen pool: `letters`, `symbols` or `all`. For `terminal` in `letters`
mode the Latin alphabet is used so the rain is never empty. The clock mosaic uses the dense
halfwidth katakana subset for `letters`/`all` and digits/dense symbols for `symbols`.

### Colours

`rain_color = "classic"` uses the neo green palette: head `#aafff0`, body `#3aec8f` (with a few
close green shades for uneven phosphor rows), tail `#146b3a`; clock glyphs `#aafff0`, blinking
colon `#3aec8f`/transparent, date `#3aec8f/0.55`.
`rain_color = "accent"` uses `view.accent` (the theme/wallpaper accent) with the same hierarchy.

## Settings

All settings are plugin-level (`[plugin_settings."maximrock/rain"]` or Settings → Plugins).
`font`, `accent`, `transparency`, `width`, `radius`, `min_height`, `justify` are the usual card
appearance settings; the saver uses `font`, `accent`, `timeout_min`, `animate`, `fps`, `show_clock`,
`rain_*` and ignores card sizes.

| Key | Type | Default | Description |
|---|---|---|---|
| `font` | string | `Noto Sans Mono CJK JP` | Monospace font for rain and clock glyphs (full halfwidth/CJK coverage). |
| `accent` | string | `primary` | Accent used when `rain_color = "accent"`: `primary`, `#rrggbb` or `#rrggbbaa`. |
| `transparency` | int 0..100 | `30` | Card background transparency (0 = solid black, 100 = transparent). |
| `width` | int 160..2000 | `320` | Card width in px; ignored by the saver. |
| `radius` | int 0..128 | `16` | Card corner radius. |
| `min_height` | int 0..4000 | `0` | Minimum card height (0 = auto). |
| `justify` | string | `""` | Card content justification (`start`, `center`, `end`, ...). |
| `timeout_min` | int 0..240 | `10` | Idle minutes before the saver appears; **0 = card only, no saver**. |
| `animate` | bool | `true` | Animate rain and clock assembly; off = static frame. |
| `fps` | int 1..30 | `6` | Rain animation frame rate. |
| `show_clock` | bool | `true` | Show the symbol-mosaic clock in the saver's bottom-right corner (never on the card). |
| `show_header` | bool | `true` | Show the card header bar. |
| `rain_alphabet` | select | `classic` | `classic`, `japanese`, `chinese`, `latin`, `russian`, `terminal`, `mixed`. |
| `rain_glyphs` | select | `all` | `letters`, `symbols` or `all`. |
| `rain_color` | select | `classic` | `classic` Matrix green (neo palette) or `accent` from the theme. |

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
