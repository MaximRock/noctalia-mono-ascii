# noctalia-mono-ascii

[![CI](https://github.com/MaximRock/noctalia-mono-ascii/actions/workflows/ci.yml/badge.svg)](https://github.com/MaximRock/noctalia-mono-ascii/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

**Mono-ascii** desktop widgets, a fullscreen night-board saver and a symbol-rain saver for the
[Noctalia](https://github.com/noctalia-dev/noctalia) shell: system metrics, GitHub activity, a day-ruler clock,
animated decorations, a large night-board card and matrix rain — in the spirit of
[`zen-dix/mono-ascii`](https://github.com/zen-dix/mono-ascii).

Most plugins are **desktop widgets** built from Noctalia's declarative `ui.*` trees; `saver` and `rain` also
ship fullscreen idle layers (`service` + `layer`) with their desktop cards. Every plugin ships
`plugin.toml`, entry scripts, and `translations/{en,ru}.json`, so settings and on-screen strings follow
Noctalia's language.

## Plugins

| Plugin | Entries | Shows | API | Family |
|---|---|---|---|---|
| [`cpu`](cpu/) | `usage` | CPU load bar, frequency, temperature, load average, per-core sparkline | 22 | system |
| [`disk`](disk/) | `usage` | used / free / total filesystem space, device model | 22 | system |
| [`ram`](ram/) | `usage` | RAM used / free / total, swap usage | 22 | system |
| [`gpu`](gpu/) | `usage` | GPU load bar, temperature, VRAM, auto-detected GPU model | 46 | system |
| [`system`](system/) | `usage` | telemetry summary: CPU / RAM / DSK / GPU / SWP rows + uptime, load, net | 46 | system |
| [`nixos`](nixos/) | `usage` | NixOS generation, `/nix/store` size, last rebuild date, closure, `/nix` usage, reboot pending | 24 | system |
| [`net`](net/) | `usage` | download / upload speed and cumulative traffic | 22 | system |
| [`github`](github/) | `activity` | GitHub contributions heatmap, streaks, public repos/followers and recent public events | 24 | integration |
| [`clock`](clock/) | `time` | large time with an animated 24-hour day ruler and current-hour ruler, date and countdown to midnight | 22 | info |
| [`anim`](anim/) | `tree`, `snowman` | animated Christmas tree (blinking star, ornaments, snow) and a winking snowman | 22 | anim |
| [`saver`](saver/) | `watch`, `board`, `card` | fullscreen idle night board (block clock, animated DAY/HOUR rulers, system footer) and a large desktop card | 36 | anim |
| [`rain`](rain/) | `watch`, `screen`, `card` | fullscreen dense classic Matrix rain after idle with a centred thin `HH:MM:SS` clock of small matrix glyph cells that falling symbols pass through and lock into, plus the desktop rain card with alphabets, filters and colours | 36 | anim |

Notes:

- **`maximrock/net` is a desktop widget only.** The top bar keeps Noctalia's built-in `network` widget;
  this plugin draws the mono-ascii traffic card on the desktop instead.
- Clicking a card toggles the **overview** and a **detailed breakdown**; clicking an
  `anim` card cycles its style. The `clock` and `saver` cards are informational and have no click action.
- `gpu` and `system` require plugin API 46 (they enable GPU monitoring with
  `noctalia.setGpuMonitoring`); `saver` and `rain` require plugin API 36 (`[[layer]]` +
  `noctalia.idle.watch`); `nixos` and `github` require plugin API 24 for direct argv `noctalia.runAsync`
  calls. Noctalia 5.6.0 supports API levels up to 56.
- **`maximrock/saver` is both a saver and a card.** Enabling the plugin starts its `watch` service: after
  `timeout_min` minutes of inactivity it shows the fullscreen `board` layer on all outputs, and any pointer
  movement or key press hides it. The desktop widget `card` (`maximrock/saver:card`) is optional and defaults
  to **560 px** wide (420..2000), larger than the other cards. The layer sits above normal windows but below
  lock surfaces; idle inhibitors (video, caffeine) are honored. If you replace Noctalia's own idle behavior
  (for example the `matrix` `foot -e neo` saver in `.dotfiles`), disable that behavior and set
  `saver.timeout_min = 2`.
- **`maximrock/rain` is the separate classic Matrix rain plugin.** The saver uses a fine, dense
  `neo`-style grid with small glyphs and a large centred `HH:MM:SS` clock whose thin digit shape
  (sampled from DejaVu Sans Regular) is filled with regular-weight matrix glyph cells. The clock
  band is kept clear of ambient rain so the thin digits stay crisp, while falling symbols pass
  through the clock, drift, land and stay locked in its mask. Cells glitch and flash, removed cells
  fly out and fade, the colon re-drops as it blinks, and the localised date under the clock decodes
  from random symbols. Seconds are shown, so changed digits re-form continuously. The screen uses
  the neo green palette dimmed for contrast; the desktop card (`maximrock/rain:card`) is unchanged
  and keeps its brighter neo styling. `rain_alphabet` chooses
  `classic`, `japanese`, `chinese`, `latin`, `russian`, `terminal` or `mixed`; `rain_glyphs` filters
  `letters`, `symbols` or `all`; `rain_color` selects classic Matrix green (neo palette) or the theme
  `accent`. Set `timeout_min = 0` to use only its card without the fullscreen saver; this works in both
  `saver` and `rain`, so two plugins can keep separate cards while only one owns the idle screen.
- **`maximrock/github` uses public GitHub data only** (no token or `gh`): the contribution calendar
  is parsed from the public contributions page and profile/events come from the unauthenticated REST
  API; results are cached in `pluginDataDir()/github-cache.json`.

## Screenshots

Each card is shown at the default 260 px width. Clicking a card toggles the detailed view
(for `net` the **overview** below switches to rate bars).

| [`cpu`](cpu/) | [`ram`](ram/) | [`disk`](disk/) |
|---|---|---|
| ![CPU usage card](screenshots/cpu-overview.png) | ![RAM usage card](screenshots/ram-overview.png) | ![Disk usage card](screenshots/disk-overview.png) |
| [`gpu`](gpu/) | [`system`](system/) | [`net`](net/) |
| ![GPU usage card](screenshots/gpu-overview.png) | ![System telemetry card](screenshots/system-overview.png) | ![Network traffic card](screenshots/net-overview.png) |

**Integrations** — [`github`](github/): public contribution heatmap and recent activity:

| Overview | Detailed view |
|---|---|
| ![GitHub activity overview](screenshots/github-overview.png) | ![GitHub activity detailed view](screenshots/github-detail.png) |

**Info** — [`clock`](clock/): day-ruler clock with 24-hour and current-hour character-cell bars:

| Overview |
|---|
| ![Day-ruler clock card](screenshots/clock-overview.png) |

**Animations** — [`anim`](anim/): a blinking Christmas tree and a winking snowman, both with falling
snow:

| Tree | Snowman |
|---|---|
| ![Animated Christmas tree](screenshots/anim-tree.png) | ![Animated snowman](screenshots/anim-snowman.png) |

**Night board** — [`saver`](saver/): fullscreen idle saver (1280×720 preview) and the large desktop card
(560×464):

| Fullscreen saver | Desktop card |
|---|---|
| ![Night board fullscreen saver](screenshots/saver.png) | ![Night board desktop card](screenshots/saver-card.png) |

**Symbol rain** — [`rain`](rain/): fullscreen saver with the centred matrix-glyph `HH:MM:SS` clock
assembled by falling symbols (1280×720 preview) and the unchanged desktop rain card (320×262):

| Fullscreen saver | Desktop card |
|---|---|
| ![Symbol rain fullscreen saver](screenshots/rain-screen.png) | ![Symbol rain desktop card](screenshots/rain-card.png) |

## Installation

### Git source (recommended)

**GUI:** *Settings → Plugins → Add source* → kind **git**, location
`https://github.com/MaximRock/noctalia-mono-ascii` — then toggle the plugins you want.

**CLI:**

```sh
noctalia msg plugins source add mono-ascii git https://github.com/MaximRock/noctalia-mono-ascii
noctalia msg plugins enable maximrock/cpu
noctalia msg plugins enable maximrock/anim
noctalia msg plugins enable maximrock/saver
noctalia msg plugins enable maximrock/rain
```

The repo root contains a [`catalog.toml`](catalog.toml), so the source is listed and compat-checked
without a full clone. Enabling a plugin exports just that plugin's directory from the source cache.
For `saver` and `rain`, enabling the plugin is enough for the fullscreen idle layer; place
`maximrock/saver:card` or `maximrock/rain:card` separately if you also want the desktop card.
Show or hide the `rain` saver immediately without waiting for idle (also with `timeout_min = 0`). A manually shown saver closes on a click anywhere or on typing / Enter; `hide` always closes it immediately:

```sh
noctalia msg plugin maximrock/rain:watch all show
noctalia msg plugin maximrock/rain:watch all hide
```

### Local path source (development)

```sh
noctalia msg plugins source add mono-ascii-dev path /path/to/noctalia-mono-ascii
```

A `path` source is read-only to Noctalia; `.luau` edits hot-reload. A plugin id is canonical — the
highest-precedence copy wins, so a dev source (or a drop-in under
`~/.local/share/noctalia/plugins/`) overrides the same plugin from another source.

### Nix (Home Manager)

The flake exposes a Home Manager module that declares the repo as a **path source** (pinned by your
`flake.lock`) and writes `plugins.enabled` / `plugin_settings`:

```nix
# flake.nix
{
  inputs = {
    noctalia.url = "github:noctalia-dev/noctalia";
    noctalia-mono-ascii.url = "github:MaximRock/noctalia-mono-ascii";
  };
}
```

```nix
# home configuration
{ inputs, ... }:
{
  imports = [
    inputs.noctalia.homeModules.default
    inputs.noctalia-mono-ascii.homeManagerModules.default
  ];

  noctalia-mono-ascii = {
    enable = true;
    # plugins = [ "cpu" "ram" "gpu" "system" "nixos" "net" "github" "clock" "disk" "anim" "saver" "rain" ];  # default: all
    settings = {
      cpu.update_ms = 1000;
      anim.fps = 12;
      anim.tree_style = "cyber";
      saver.timeout_min = 0;
      rain.timeout_min = 2;
    };
  };
}
```

Module options:

| Option | Type | Default | Description |
|---|---|---|---|
| `enable` | bool | `false` | Enable the module. |
| `plugins` | list of enum | all | Short plugin names (`cpu`, `disk`, …) to enable; ids are `maximrock/<name>`. |
| `settings` | attrs of attrs | `{}` | Per-plugin settings, written to `[plugin_settings."maximrock/<name>"]`. Only enabled plugins are written. |
| `sourceName` | string | `"mono-ascii"` | Name of the Noctalia plugin source. |
| `addDefaultSources` | bool | `true` | Also declare Noctalia's built-in `official` and `community` git sources. An explicit `plugins.source` list replaces the built-in defaults, so the module re-declares them; set to `false` to manage the full source list yourself. |

The flake also exposes the same module as `homeModules.{default,noctalia-mono-ascii}` (an alias matching
Noctalia's own flake output name).

## Configuration

Settings are declared in each plugin's `plugin.toml` as `[[setting]]` blocks and read with
`noctalia.getConfig(key)`; the runtime validates types and clamps numeric values.

- **GUI:** *Settings → Plugins* — the gear on the plugin row edits its settings.
- **Declarative config:** `[plugin_settings."maximrock/<name>"]` in `~/.config/noctalia/*.toml`:

```toml
[plugin_settings."maximrock/cpu"]
update_ms = 1000
cores = "bars"

[plugin_settings."maximrock/anim"]
fps = 12
tree_style = "cyber"
snow = true

[plugin_settings."maximrock/saver"]
timeout_min = 0
width = 560
show_stats = true
animate = true

[plugin_settings."maximrock/rain"]
timeout_min = 2
rain_alphabet = "classic"
rain_glyphs = "all"
rain_color = "classic"
show_clock = true
```

The `saver` and `rain` settings apply to both the fullscreen layer and the card; `width` and `transparency`
only affect the card (the saver/rain layer is always opaque). The cards are optional and placed like any
other desktop widget (`type = "maximrock/saver:card"` / `"maximrock/rain:card"`). `timeout_min = 0`
disables the fullscreen saver of that plugin and keeps only its card.

Widget **placement** (position, size, rotation) is host-owned: place cards in the desktop-widgets edit
mode or declaratively:

```toml
[desktop_widgets]
enabled = true

[desktop_widgets.widget.mono_cpu]
type = "maximrock/cpu:usage"
output = "DP-1"
cx = 300.0
cy = 300.0
```

### Common settings (all system plugins)

| Key | Type | Default | Description |
|---|---|---|---|
| `font` | string | `FiraCode Nerd Font Mono` | Monospace font of the card. |
| `accent` | string | `primary` | Accent color: `primary` (theme role), `#rrggbb` or `#rrggbbaa`. |
| `transparency` | int 0..100 | `30` | Background transparency (0 = solid black). |
| `bar` | select | `segments` | Bar style: `segments` (colored blocks) or `ascii` (character bar). |
| `glyphs` | select | `blocks` | Glyph bank for ASCII bars: `blocks`, `chars`, `dots`, `shade`. |
| `width` | int 120..2000 | `260` | Card width in px. |
| `radius` | int 0..128 | `16` | Corner radius. |
| `segments` | int 4..64 | `16` | Segment count when `bar = "segments"`. |
| `ascii_cells` | int 8..64 | `18` | Cell count when `bar = "ascii"`. |
| `min_height` | int 0..4000 | `0` | Minimum card height (0 = auto). |
| `justify` | string | `""` | Content justification: `start`, `center`, `end`, `space_between`, … |

Per-plugin settings (`update_ms`, `show_temp`, `cores`, `path`, `interface`, `rows`, …) are listed in
each plugin's [README](cpu/). `anim`, `github`, `clock`, `saver` and `rain` have a smaller common set (`font`,
`accent`, `transparency`, `width`, `radius`, `min_height`, `justify`): `anim` adds `fps`, `animate`, `snow`,
`show_header`, `tree_style`, `snowman_style`; `github` adds `username`, `update_ms`, `graph_weeks`,
`show_graph`, `show_events`, `show_profile`, `animate`, `fps`; `clock` adds `show_date`,
`show_seconds`, `use_24h`, `animate`; `saver` adds `timeout_min`, `show_stats`, `animate`, and its card
width defaults to `560` (range `420..2000`); `rain` adds `timeout_min`, `animate`, `fps`, `show_clock`,
`show_header`, `rain_alphabet`, `rain_glyphs`, `rain_color`, its card width defaults to `320`
(range `160..2000`), and its font defaults to `Noto Sans Mono CJK JP` (exact halfwidth/CJK cell widths;
`russian`/`terminal` switch to `FiraCode Nerd Font Mono` automatically).

## Development

```sh
scripts/sync-shared.sh          # copy shared/*.luau into every <plugin>/lib/
scripts/sync-shared.sh --check  # CI mode: fail on drift
scripts/check-plugins.py        # manifests, catalog.toml, shared keys, translations
scripts/check.sh                # all of the above + noctalia plugins lint .
```

- `shared/` is the single source of truth for the common Luau modules (`mono_ascii.luau`,
  `config.luau`); `scripts/sync-shared.sh` mirrors it into each plugin's `lib/`, and the copies are
  committed so a git source export stays self-contained.
- `scripts/check-plugins.py` cross-checks `plugin.toml` against `catalog.toml`, the keys the runtime
  actually reads (`shared/config.luau` sections + appearance keys), and `translations/{en,ru}.json`
  (identical key sets, every `label_key` / `mono.tr()` key resolves, no unused keys).
- CI runs the same checks in an Arch container plus `nix flake check` — see
  [.github/workflows/ci.yml](.github/workflows/ci.yml).

To add a plugin: create `<name>/plugin.toml` (id `maximrock/<name>`, `plugin_api`), add its section to
`shared/config.luau`, declare `[[setting]]` keys that exist there, add `translations/{en,ru}.json`,
append a `[[plugin]]` row to `catalog.toml`, run `scripts/check.sh`.

## Credits

- **Inspiration:** [`zen-dix/mono-ascii`](https://github.com/zen-dix/mono-ascii) (MIT) — the
  monospaced ASCII/TUI widget idea and visual language. The Luau code and ASCII artwork in this
  repository are original works for Noctalia; see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
- **Noctalia:** [noctalia-dev/noctalia](https://github.com/noctalia-dev/noctalia) and its plugin
  platform.

## License

[MIT](LICENSE) © MaximRock
