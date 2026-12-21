--!nonstrict
-- Original ASCII frames for anim plugin (tree + snowman).
--
-- 12-frame art loop (default 4 FPS = 3 s cycle):
--   tree:    star cycles *, +, x every 4 frames; two symmetric ornament
--            groups swap lit/dim every 6 frames; 10 rows (^ tiers + trunk);
--   snowman: 5 rows — hat, face (-.0), arms/body \( * )/, body ( * ),
--            base (_____); winks on frames 5-6 (right eye 0 -> ^); waving
--            style alternates its right arm; blizzard style has denser snow.
--
-- Both artworks are centered on a fixed axis. The grid width follows the
-- card width (about 7 px per character), so the snow layer spans the card
-- with equal side insets. Snow is driven by snowTick: flakes fall one row
-- per snowTick (top-to-bottom, wrapping), occupy only free cells outside
-- the figure, and are inset evenly from the left/right edges.
--
-- No code/art copied from zen-dix/mono-ascii or other ASCII sources; the
-- animation idea is inspired by zen-dix/mono-ascii (MIT).

local M = {}

local FRAME_COUNT = 12
local CHAR_PX = 7 -- approximate monospace advance of the 11 px art font
local CARD_PADDING = 28 -- 14 px card padding on both sides
local SNOW_MARGIN = 2 -- empty columns kept on both sides of the snow layer

M.frame_count = FRAME_COUNT

-- Column count for the card's content width (always odd, so the art axis
-- matches the card center exactly). At the default width = 260 px this is
-- 33 columns (232 px of content / 7 px).
local function columnsForWidth(width)
  local contentW = (tonumber(width) or 260) - CARD_PADDING
  local cols = math.floor(contentW / CHAR_PX)
  if cols % 2 == 0 then cols = cols - 1 end
  if cols < 21 then cols = 21 end
  if cols > 121 then cols = 121 end
  return cols
end

M.columnsForWidth = columnsForWidth

M.tree = {
  height = 10,
  styles = {
    classic = {
      foliage = "^",
      lit = { "o", "@", "O", "*" },
      dim = ".",
      star_chars = { "*", "+", "x" },
      trunk = "|||",
      snow_chars = { ".", "*", "+" },
      flakes = 8,
    },
    cyber = {
      foliage = "^",
      lit = { "0", "1", "#", "@" },
      dim = "-",
      star_chars = { "*", "#", "@" },
      trunk = "[#]",
      snow_chars = { ".", ":", ";" },
      flakes = 8,
    },
    blizzard = {
      foliage = "^",
      lit = { "*", "+", "x", "o" },
      dim = ",",
      star_chars = { "*", "+", "x" },
      trunk = "|||",
      snow_chars = { "*", "+", "x", "." },
      flakes = 12,
    },
  },
}

M.snowman = {
  height = 5,
  styles = {
    chill = {
      snow_chars = { ".", "*" },
      flakes = 8,
    },
    waving = {
      snow_chars = { ".", "*", "+" },
      flakes = 8,
    },
    blizzard = {
      snow_chars = { "*", "+", "x", ".", ";" },
      flakes = 12,
    },
  },
}

-- Grid helpers ------------------------------------------------------------

local function newGrid(w, h)
  local grid, kinds, blocked = {}, {}, {}
  for r = 1, h do
    grid[r], kinds[r], blocked[r] = {}, {}, {}
    for c = 1, w do
      grid[r][c] = " "
      kinds[r][c] = "base"
      blocked[r][c] = false
    end
  end
  return grid, kinds, blocked
end

local function put(grid, kinds, blocked, w, h, r, c, ch, kind)
  if r < 1 or r > h or c < 1 or c > w then return end
  grid[r][c] = ch
  kinds[r][c] = kind or "base"
  blocked[r][c] = true
end

-- Draw a row span; every cell in the span (including internal spaces) is
-- blocked for snow, so flakes never appear inside a figure.
local function putRow(grid, kinds, blocked, w, h, r, startCol, text, kind)
  kind = kind or "base"
  for i = 1, #text do
    local c = startCol + i - 1
    if c >= 1 and c <= w then
      blocked[r][c] = true
      local ch = text:sub(i, i)
      if ch ~= " " then
        grid[r][c] = ch
        kinds[r][c] = kind
      end
    end
  end
end

local function putCentered(grid, kinds, blocked, w, h, r, text, kind)
  local startCol = math.floor((w - #text) / 2) + 1
  putRow(grid, kinds, blocked, w, h, r, startCol, text, kind)
  return startCol
end

-- Evenly spaced, left/right symmetric snowflake columns inside the card:
-- `count` columns from (SNOW_MARGIN + 1) to (w - SNOW_MARGIN).
local function flakeColumns(w, count)
  local cols = {}
  local first = SNOW_MARGIN + 1
  local last = w - SNOW_MARGIN
  if count <= 1 or last <= first then
    cols[1] = math.floor(w / 2) + 1
    return cols
  end
  for i = 0, count - 1 do
    local pos = first + math.floor((last - first) * i / (count - 1) + 0.5)
    cols[i + 1] = pos
  end
  return cols
end

local function addSnow(grid, kinds, blocked, w, h, style, snowTick, snow)
  if not snow then return end
  local chars = style.snow_chars
  local count = style.flakes or 0
  if type(chars) ~= "table" or #chars == 0 or count <= 0 then return end
  local t = math.floor(tonumber(snowTick) or 0)
  local cols = flakeColumns(w, count)
  for i, baseCol in ipairs(cols) do
    local start = ((i - 1) * 3) % h
    -- Falls one row per snowTick: row index grows with t, wraps h -> 1.
    local row = ((start + t) % h) + 1
    local sway = 0
    if i % 2 == 0 then
      sway = ((math.floor(t / 4) + i) % 3) - 1
    end
    local col = baseCol + sway
    if col < 1 then col = 1 elseif col > w then col = w end
    if not blocked[row][col] and grid[row][col] == " " then
      grid[row][col] = chars[((i - 1) % #chars) + 1]
      kinds[row][col] = "muted"
    end
  end
end

-- Convert one grid row into colored runs: { { text, kind }, ... }.
-- Spaces are merged into the following run (as leading spaces). Trailing
-- spaces stay on the last run so every row measures exactly `w` columns;
-- the renderer centers that block inside the card content.
local function rowRuns(grid, kinds, r, w)
  local runs = {}
  local pending = ""
  for c = 1, w do
    local ch = grid[r][c]
    if ch == " " then
      pending = pending .. " "
    else
      local k = kinds[r][c] or "base"
      local last = runs[#runs]
      if last ~= nil and last.kind == k then
        last.text = last.text .. pending .. ch
      else
        runs[#runs + 1] = { text = pending .. ch, kind = k }
      end
      pending = ""
    end
  end
  if #runs == 0 then
    runs[1] = { text = string.rep(" ", w), kind = "base" }
  elseif pending ~= "" then
    runs[#runs].text = runs[#runs].text .. pending
  end
  return runs
end

local function normalizeFrame(frame)
  local f = math.floor(tonumber(frame) or 0) % FRAME_COUNT
  if f < 0 then f = f + FRAME_COUNT end
  return f
end

-- Tree ---------------------------------------------------------------------

local function treeFrame(styleName, frame, snowTick, snow, width)
  local style = M.tree.styles[styleName] or M.tree.styles.classic
  local f = normalizeFrame(frame)
  local w = columnsForWidth(width)
  local h = M.tree.height
  local center = math.floor(w / 2) + 1
  local grid, kinds, blocked = newGrid(w, h)

  -- Row 1: star centered over the tree axis.
  local stars = style.star_chars
  local star = stars[(math.floor(f / 4) % #stars) + 1]
  put(grid, kinds, blocked, w, h, 1, center, star, "accent")

  -- Rows 2..9: 8 symmetric foliage tiers (widths 1, 3, ..., 15).
  -- Odd offsets from the center are ornaments (symmetric pairs); even
  -- offsets are foliage. Two ornament groups swap lit/dim every 6 frames.
  local litPhase = math.floor(f / 6) % 2
  for level = 0, 7 do
    local r = 2 + level
    for d = -level, level do
      local c = center + d
      if math.abs(d) % 2 == 1 then
        local pair = math.floor(math.abs(d) / 2)
        local group = (level + pair) % 2
        local on = (litPhase == 0) == (group == 0)
        if on then
          local chars = style.lit
          put(grid, kinds, blocked, w, h, r, c, chars[((pair + level) % #chars) + 1], "accent")
        else
          put(grid, kinds, blocked, w, h, r, c, style.dim, "muted")
        end
      else
        put(grid, kinds, blocked, w, h, r, c, style.foliage, "base")
      end
    end
  end

  -- Row 10: centered trunk.
  putCentered(grid, kinds, blocked, w, h, 10, style.trunk, "base")

  addSnow(grid, kinds, blocked, w, h, style, snowTick, snow)
  local rows = {}
  for r = 1, h do rows[r] = rowRuns(grid, kinds, r, w) end
  return rows
end

-- Snowman ------------------------------------------------------------------

local function snowmanFrame(styleName, frame, snowTick, snow, width)
  local style = M.snowman.styles[styleName] or M.snowman.styles.chill
  local f = normalizeFrame(frame)
  local w = columnsForWidth(width)
  local h = M.snowman.height
  local grid, kinds, blocked = newGrid(w, h)

  -- Row 1: hat centered over the face.
  putCentered(grid, kinds, blocked, w, h, 1, "_===_", "base")

  -- Row 2: face (-.0); wink on frames 5-6 of the 12-frame loop: (-.^).
  -- The dash (carrot) is accent colored.
  local wink = (f == 4 or f == 5)
  local face = wink and "(-.^)" or "(-.0)"
  local faceStart = putCentered(grid, kinds, blocked, w, h, 2, face, "base")
  kinds[2][faceStart + 1] = "accent" -- the '-' carrot

  -- Row 3: arms + upper body \( * )/. Waving style alternates the right arm.
  local armLeft = "\\"
  local armRight = "/"
  if styleName == "waving" then
    armRight = (math.floor(f / 3) % 2 == 0) and "/" or "\\"
  end
  local bodyTop = armLeft .. "( * )" .. armRight
  local topStart = putCentered(grid, kinds, blocked, w, h, 3, bodyTop, "base")
  kinds[3][topStart] = "accent" -- left arm
  kinds[3][topStart + 3] = "accent" -- button *
  kinds[3][topStart + 6] = "accent" -- right arm

  -- Row 4: body ( * ) with accent button.
  local bodyStart = putCentered(grid, kinds, blocked, w, h, 4, "( * )", "base")
  kinds[4][bodyStart + 2] = "accent"

  -- Row 5: base.
  putCentered(grid, kinds, blocked, w, h, 5, "(_____)", "base")

  addSnow(grid, kinds, blocked, w, h, style, snowTick, snow)
  local rows = {}
  for r = 1, h do rows[r] = rowRuns(grid, kinds, r, w) end
  return rows
end

function M.tree.frame(styleName, frame, snowTick, snow, width)
  return treeFrame(styleName, frame, snowTick, snow, width)
end

function M.snowman.frame(styleName, frame, snowTick, snow, width)
  return snowmanFrame(styleName, frame, snowTick, snow, width)
end

return M
