# maximrock/rain — Symbol rain

Part of [noctalia-mono-ascii](../README.md) — mono-ascii widgets for the Noctalia shell.

A separate classic Matrix symbol-rain plugin in two forms: a fullscreen idle saver (`service` +
`layer`) and a desktop rain card (`desktop_widget`). The saver shows a large centred `HH:MM:SS`
clock whose digits are a thin-typeface mask filled with small matrix glyph cells; symbols fall through
the clock area and lock into its cells. The card is unchanged pure rain (no clock).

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

- **Rain (saver):** modelled on `neo` and the matrix-clock reference: a fine dense character grid
  (about 165×41 cells on 1080p, 22 px Noto glyphs, 24 px rows) with streams in ~52% of columns,
  speeds 4.5–12 rows/s, long trails (~45–70% of the screen height), 1–2 cell gaps and glyphs
  mutating every ~0.33 s. The fullscreen layer uses the neo palette dimmed for contrast (mint head
  `#aafff0` at 78% alpha, four dim green body shades at 44–54% alpha); the desktop card keeps its
  own brighter styling. The clock band is kept clear of ambient rain so the thin clock glyphs stay
  crisp; dense rain fills the rest of the screen. The time-based glyph hashes are cached per tick
  and rendered through a small retained grid, keeping the Lua frame cost within Noctalia's CPU
  budget even at this cell density.
- **Clock (saver only):** centred `HH:MM:SS` in a thinner, more elegant matrix-clock style. The
  digits are not blocks and not a coarse 7×9 bitmap: high-resolution master bitmaps of DejaVu Sans
  Regular digits (embedded in `rain/clock_masks.luau`) are sampled into the live cell grid (about
  21×15 cells per digit on 1080p; colon 11 cells wide) and every mask cell is a regular-weight
  (not bold) matrix glyph in bright white-mint `#eaffef`.
  - Each new mask cell spawns a particle above the screen that falls through the rain with a short
    trail, horizontal drift and easing, then lands in its cell. A contiguous row segment lights up
    when its last glyph lands. Falling symbols keep the rain colour outside the clock band and use
    the clock colour once inside it, so the thin digits read cleanly while symbols visibly pass
    through the clock and stay there.
  - Seconds tick every second (`HH:MM:SS`); only the changed digit slots and blipping colon are
    released, fly up/out with gravity, fade, and re-form from falling symbols — a continuous test
    of the effect. Unchanged digits stay locked. The colon blinks by releasing its cells on odd
    seconds and dropping them back on even seconds. Locked cells glitch glyphs periodically (cached
    per cell until the next glyph change) and the clock flashes brighter on every tick.
    `animate = false` shows the clock settled immediately.
  - A localised date line `[ THU 31.12.2026 · WEEK 53 ]` sits centred under the clock and decodes
    from random symbols (first ~0.7 s) with a flash before settling.
  - The clock geometry scales with the screen (about 21×15 cell masks for a digit, roughly 85–90% of
    width on 1080p), centred horizontally at ~42% of screen height.
- **Font and alignment:** the default font is `Noto Sans Mono CJK JP`, which has exact 0.5em
  halfwidth Latin/katakana/punctuation and 1em CJK widths, so every column lines up. `russian`
  and `terminal` automatically use `FiraCode Nerd Font Mono` (Noto's Cyrillic is proportional);
  `Noto Sans Mono CJK JP` is recommended if you override `font`. Screen rows use half-cell unit
  strings (wide CJK glyphs occupy two units), which lets halfwidth clock glyphs overlay any
  alphabet without shifting columns.
- **Card:** unchanged pure rain grid inside `mono.card` with an optional header
  `[ RAIN // MATRIX ] [ 6 FPS ]`. Width controls the number of columns; rows scale from width
  (about 320×262 px by default).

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

`rain_color = "classic"` uses the neo green palette: on the saver the rain is dimmed green
(mint head at 78% alpha, `#3aec8f`-family body shades at 44–54% alpha), clock glyphs are bright
`#eaffef` with a `#ffffff` tick flash and the date is `#3aec8f/0.62`. The desktop card keeps the
original opaque neo palette (`#aafff0` head, `#3aec8f` body, `#146b3a` tail).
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
| `show_clock` | bool | `true` | Show the centred matrix-glyph clock in the saver (never on the card). |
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

Show or hide the saver immediately without waiting for idle (also works with `timeout_min = 0`):

```sh
noctalia msg plugin maximrock/rain:watch all show
noctalia msg plugin maximrock/rain:watch all hide
```

A manually shown saver can be dismissed with ordinary input: click anywhere (or start typing /
press Enter into the hidden focused input). The short 1.2 s quiet window after `show` keeps the
Enter that launched the command from hiding it immediately; after that the idle watcher handles
inactivity normally again (and `hide` always closes the layer immediately).
