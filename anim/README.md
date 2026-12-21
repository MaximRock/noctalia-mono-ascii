# maximrock/anim — Animations

Part of [noctalia-mono-ascii](../README.md) — mono-ascii desktop widgets for the Noctalia shell.

Animated decorative desktop widgets: a Christmas tree with a blinking star, twinkling ornaments and
falling snow, and a snowman that winks and, in the waving style, waves its right arm. Pure `anim`
family — no system metrics, the animation is the point.

The ASCII artwork is **original**; the animation idea is inspired by
[`zen-dix/mono-ascii`](https://github.com/zen-dix/mono-ascii) (MIT) — see
[THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md). The tree is 10 rows of symmetric `^` tiers; the
snowman is a compact 5-row figure (hat `_===_`, face `(-.0)`, arms/body `\( * )/`, body `( * )`,
base `(_____)`). Art rows are packed tightly, centered on a fixed axis, and the grid width follows the
card width (~33 columns at the default 260 px) so the falling-snow layer spans the whole card with
equal side insets. Accent-colored details: star, lit ornaments, carrot dash, snowman arms and buttons.
The 12-frame loop is stepped from `onFrameTick` at the configured `fps` (default `4` = calm 3-second
cycle: the star changes every 1 s, ornament groups swap every 1.5 s, the snowman winks for ~0.5 s);
snow falls one row every 3 frames (~0.75 s at 4 fps), top-to-bottom and wrapping seamlessly.

- Entries: `tree` (`tree.luau`), `snowman` (`snowman.luau`) — full ids `maximrock/anim:tree`,
  `maximrock/anim:snowman`
- Family: `anim` · tags: `desktop`, `animation`, `fun`
- `plugin_api = 22` · license MIT · translations: en, ru
- **Click** cycles the style (tree: `classic → cyber → blizzard`; snowman: `chill → waving → blizzard`).
- Animation needs `desktopWidget.setNeedsFrameTick(true)` (frames coalesced by the host); set
  `animate = false` for a static picture. `snow = false` turns the card-wide falling-snow layer off.

## Screenshot

| Tree | Snowman |
|---|---|
| ![maximrock/anim tree](../screenshots/anim-tree.png) | ![maximrock/anim snowman](../screenshots/anim-snowman.png) |

## Settings

Common subset: `font`, `accent`, `transparency`, `width`, `radius`, `min_height`, `justify`
(documented in the [main README](../README.md#common-settings-all-system-plugins)).

| Key | Type | Default | Description |
|---|---|---|---|
| `fps` | int 1..30 | `4` | Animation frames per second (12-frame loop; 4 fps = 3 s). |
| `animate` | bool | `true` | Enable animation. |
| `snow` | bool | `true` | Show the falling-snow effect. |
| `show_header` | bool | `true` | Show the header bar (`ANIM // TREE` / `ANIM // SNOWMAN`). |
| `tree_style` | select | `classic` | Tree style: `classic`, `cyber`, `blizzard`. |
| `snowman_style` | select | `chill` | Snowman style: `chill`, `waving`, `blizzard`. |

## Example

```toml
[plugin_settings."maximrock/anim"]
fps = 15
tree_style = "blizzard"
snowman_style = "waving"
```

```toml
[desktop_widgets.widget.mono_tree]
type = "maximrock/anim:tree"
output = "DP-1"
cx = 1000.0
cy = 300.0

[desktop_widgets.widget.mono_snowman]
type = "maximrock/anim:snowman"
output = "DP-1"
cx = 1000.0
cy = 620.0
```
