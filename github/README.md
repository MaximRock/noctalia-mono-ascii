# maximrock/github — GitHub activity

Part of [noctalia-mono-ascii](../README.md) — mono-ascii desktop widgets for the Noctalia shell.

GitHub activity card in a monospaced TUI style: contribution totals, streaks, a contribution
heatmap, public repositories/followers and recent public events — without a token or the `gh` CLI.

- Entry: `activity` (`desktop.luau`), full id `maximrock/github:activity`
- Family: `integration` · tags: `desktop`, `integration`, `utility`
- `plugin_api = 24` · license MIT · translations: en, ru
- **Click** toggles overview ↔ detailed view.

## Overview

- `CONTRIB` — contributions today and over the last 7 days
- `STREAK` — current streak (ending today or yesterday) and best streak over the year
- contribution heatmap for the last `graph_weeks` weeks (7 rows, Sunday–Saturday), colored by
  contribution level with the theme accent
- footer — year total, public repos, followers, the latest public event (`PUSHED …`,
  `STAR …`, `PR …`, …) with its age, and `SYNCED` (age of the last successful refresh)
- with `animate = true` (default): the header indicator pulses, a diagonal highlight wave runs
  across active heatmap cells, every 4 seconds the footer cycles through the 5 latest events, and
  the `SYNCING` dots animate while loading (`animate = false` renders a static card)

## Detailed view

- `TODAY`, `WEEK` (7 days), `MONTH` (30 days), `YEAR` (last 12 months) contribution totals
- `MONTH` — best day count; `STREAK` — current and best streaks
- `PROFILE` — public repositories and followers
- `ACTIVITY` — the three latest public events (`PUSH`, `PR`, `ISSUE`, `REVIEW`, `RELEASE`, `STAR`, …)
  with repository name and age; the leading marker blinks while animation is enabled
- `SYNCED` — age of the last successful refresh (updated every animation frame)

## Data sources and caching

All data is public; no GitHub token or `gh` is used.

- Contribution calendar: `https://github.com/users/<login>/contributions` — daily cells
  (`data-date`, `data-level`) and exact contribution counts from the tooltips.
- Profile: `https://api.github.com/users/<login>` — public repositories and followers.
- Events: `https://api.github.com/users/<login>/events/public?per_page=100` — recent public events.

Requests run asynchronously via `curl` argv calls in `noctalia.runAsync` (no shell). The combined
result is cached in `pluginDataDir()/github-cache.json` and shown immediately on the next start;
if a refresh fails, cached data stays on screen with a `STALE` / `OFFLINE` indicator.

The unauthenticated REST API allows 60 requests per hour; the card makes 2 REST requests per
refresh, so the default 3-minute interval uses 40 requests per hour. On HTTP 403/429 the plugin
backs off for 15 minutes. When `username` is empty, the plugin tries
`git config --global github.user`; otherwise the card shows `SET USERNAME`. Unknown logins show
`USER NOT FOUND`; if the contribution page markup changes, profile and events keep working and the
calendar shows `N/A`.

## Settings

Common appearance settings (`font`, `accent`, `transparency`, `width`, `radius`, `min_height`,
`justify`) are documented in the [main README](../README.md#common-settings-all-system-plugins).

| Key | Type | Default | Description |
|---|---|---|---|
| `username` | string | `""` | GitHub login; empty tries `git config --global github.user`. |
| `update_ms` | int 180000..300000 | `180000` | Background refresh interval in ms (default 3 min = 40 of 60 req/h API limit). |
| `graph_weeks` | int 8..26 | `16` | Number of weeks shown in the contribution heatmap. |
| `show_graph` | bool | `true` | Show the contribution heatmap in the overview. |
| `show_events` | bool | `true` | Show the latest event in the overview and recent activity in the detailed view. |
| `show_profile` | bool | `true` | Show public repositories and followers. |
| `animate` | bool | `true` | Animate the header pulse, heatmap wave, event ticker and `SYNCING` dots. |
| `fps` | int 1..30 | `4` | Animation frame rate. |

## Example

```toml
[plugin_settings."maximrock/github"]
username = "octocat"
update_ms = 180000
graph_weeks = 16
show_graph = true
show_events = true
show_profile = true
animate = true
fps = 4
```

```toml
[desktop_widgets.widget.mono_github]
type = "maximrock/github:activity"
output = "DP-1"
cx = 420.0
cy = 300.0
```
