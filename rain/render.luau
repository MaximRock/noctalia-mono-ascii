--!nonstrict
-- maximrock/rain renderer: classic matrix rain for the fullscreen layer
-- (with a heavy-typeface clock assembled from falling glyph cells) and the
-- unchanged desktop rain card.

local model = require("./rain.luau")
local mono = require("./lib/mono_ascii.luau")

local M = {}

local SCREEN_DENSITY = 0.52
local SCREEN_SPEED_MIN = 4.5
local SCREEN_SPEED_MAX = 12.0
local SCREEN_TRAIL_LO = 0.45
local SCREEN_TRAIL_HI = 0.25
local CARD_DENSITY = 1.0

local function label(view, props)
  props.fontFamily = props.fontFamily or view.font
  return ui.label(props)
end

local function weekdayText(wday)
  local d = tonumber(wday) or 2
  if d == 1 then return mono.tr("wd_sun") end
  if d == 2 then return mono.tr("wd_mon") end
  if d == 3 then return mono.tr("wd_tue") end
  if d == 4 then return mono.tr("wd_wed") end
  if d == 5 then return mono.tr("wd_thu") end
  if d == 6 then return mono.tr("wd_fri") end
  return mono.tr("wd_sat")
end

function M.nowTable()
  local ok, t = pcall(os.date, "*t")
  if ok and type(t) == "table" then return t end
  return { year = 1970, month = 1, day = 1, hour = 0, min = 0, sec = 0, wday = 2, yday = 1 }
end

function M.clockText(t)
  local h = math.floor(tonumber(t and t.hour) or 0) % 24
  local m = math.floor(tonumber(t and t.min) or 0) % 60
  return string.format("%02d:%02d", h, m)
end

function M.clockTextSeconds(t)
  local h = math.floor(tonumber(t and t.hour) or 0) % 24
  local m = math.floor(tonumber(t and t.min) or 0) % 60
  local s = math.floor(tonumber(t and t.sec) or 0) % 60
  return string.format("%02d:%02d:%02d", h, m, s)
end

function M.dateTag(t)
  local day = tonumber(t and t.day) or 1
  local month = tonumber(t and t.month) or 1
  local year = tonumber(t and t.year) or 1970
  local week = model.isoWeek(t)
  return string.format("[ %s %02d.%02d.%04d · %s %d ]",
    weekdayText(t and t.wday), day, month, year, mono.tr("week_word"), week)
end

-- Build one ui.row from a range of a grid row. Spaces are merged into the
-- previous colour run so a row needs only a few labels.
local function renderRow(view, cells, colors, fontSize, font, blank, from, to, rowHeight, weight)
  local first = from or 1
  local last = to or #cells
  local base = "on_surface"
  local runs = {}
  if last >= first then
    local lastColor = base
    -- Start from the first visible glyph colour so leading blanks do not need
    -- a separate label.
    for i = first, last do
      local ch = cells[i] or blank
      if ch ~= "" and ch ~= " " and ch ~= "　" and ch ~= blank and colors[i] ~= nil then
        lastColor = colors[i]
        break
      end
    end
    local currentColor = nil
    local runStart = first
    local weightTable = type(weight) == "table"
    for i = first, last do
      local ch = cells[i] or blank
      local blankish = ch == "" or ch == " " or ch == "　" or ch == blank
      local col = colors[i]
      if not blankish and col ~= nil then lastColor = col end
      local useColor = lastColor or base
      if currentColor == nil then currentColor = useColor end
      if useColor ~= currentColor then
        local runWeight = weight
        if weightTable then runWeight = weight[currentColor] end
        runs[#runs + 1] = label(view, {
          text = table.concat(cells, "", runStart, i - 1),
          fontSize = fontSize,
          color = currentColor,
          fontFamily = font,
          fontWeight = runWeight,
        })
        currentColor = useColor
        runStart = i
      end
    end
    local runWeight = weight
    if weightTable then runWeight = weight[currentColor] end
    runs[#runs + 1] = label(view, {
      text = table.concat(cells, "", runStart, last),
      fontSize = fontSize,
      color = currentColor or base,
      fontFamily = font,
      fontWeight = runWeight,
    })
  end
  if #runs == 0 then
    runs[1] = label(view, { text = blank or " ", fontSize = fontSize, color = base, fontFamily = font, fontWeight = weight })
  end
  local rowProps = { gap = 0, align = "center", justify = "start" }
  if rowHeight and rowHeight > 0 then rowProps.height = rowHeight end
  return ui.row(rowProps, runs)
end

local paletteCache = {}
local function screenPalette(view)
  local mode = model.normalizeColor(view.rain_color)
  local accent = type(view.accent) == "string" and view.accent ~= "" and view.accent or "primary"
  local key = mode .. ":" .. accent
  local palette = paletteCache[key]
  if palette == nil then
    palette = model.palette(view, mono.withAlpha)
    paletteCache[key] = palette
  end
  return palette
end

local function newGrid(rows, cols, blank)
  local chars, colors = {}, {}
  for r = 1, rows do
    local cr, co = {}, {}
    for c = 1, cols do cr[c] = blank; co[c] = nil end
    chars[r] = cr
    colors[r] = co
  end
  return chars, colors
end

-- Legacy token fill used by the desktop card (kept unchanged so the card
-- stays exactly as it was).
local function fillRain(state, rows, cols, cellW, palette, t, chars, colors)
  local tick = math.floor(t * 3)
  local seed = state.seed
  local pool = state.pool
  local poolSize = state.poolSize
  local headColor = palette.levels[1]
  local tailColor = palette.levels[3]
  local bodyByRow = {}
  for r = 1, rows do bodyByRow[r] = model.bodyColor(palette, r) end
  for col = 1, cols do
    local c = state.columns[col]
    if c.active then
      local pos = (c.phase + t * c.speed) % c.cycle
      local head = math.floor(pos - c.trail)
      local trail = c.trail
      for dist = 0, trail - 1 do
        local row = head - dist
        if row >= 1 and row <= rows then
          local idx = model.hash(col, row, tick, seed) % poolSize + 1
          local glyph = pool[idx]
          local cr = chars[row]
          local co = colors[row]
          cr[col] = cellW == 2 and model.cellText(glyph, 2) or glyph
          local color
          if dist == 0 then color = headColor
          elseif dist >= trail - 1 then color = tailColor
          else color = bodyByRow[row] end
          co[col] = color
        end
      end
    end
  end
end

local screenGridCache = {}
local screenStateCache = {}
local clockPoolCache = {}

local function screenGrid(rows, cols, blank)
  local key = rows .. ":" .. cols
  local g = screenGridCache[key]
  if g == nil then
    local chars, colors = newGrid(rows, cols, blank)
    g = { chars = chars, colors = colors }
    screenGridCache[key] = g
    return chars, colors
  end
  local chars, colors = g.chars, g.colors
  for r = 1, rows do
    local cr, co = chars[r], colors[r]
    for c = 1, cols do cr[c] = blank; co[c] = nil end
  end
  return chars, colors
end

local function screenState(cols, rows, alphabet, glyphs, seed)
  local key = table.concat({ cols, rows, alphabet, tostring(glyphs or "all"), seed, SCREEN_DENSITY,
    SCREEN_SPEED_MIN, SCREEN_SPEED_MAX, SCREEN_TRAIL_LO, SCREEN_TRAIL_HI }, ":")
  local state = screenStateCache[key]
  if state == nil then
    state = model.newState(cols, rows, {
      alphabet = alphabet,
      glyphs = glyphs,
      density = SCREEN_DENSITY,
      seed = seed,
      speedMin = SCREEN_SPEED_MIN,
      speedMax = SCREEN_SPEED_MAX,
      trailLo = SCREEN_TRAIL_LO,
      trailHi = SCREEN_TRAIL_HI,
      gapMin = 1,
      gapMax = 2,
    })
    state.glyphIndex = {}
    state.glyphStamp = {}
    screenStateCache[key] = state
  end
  return state
end

local function screenClockPool(glyphs, font)
  local key = tostring(glyphs or "all") .. ":" .. tostring(font)
  local pool = clockPoolCache[key]
  if pool == nil then
    pool = model.clockPool(glyphs, font)
    clockPoolCache[key] = pool
  end
  return pool
end

-- Screen rain on half-cell units: every unit has the same advance (0.5em for
-- Noto, 0.615em for Fira). Wide CJK glyphs take a glyph unit followed by an
-- empty placeholder unit (0em); halfwidth glyphs are padded with one space.
-- skip = { r0, r1, c0, c1 } leaves the clock band empty for overlayClock.
local function fillScreenRain(state, rows, cols, cellW, palette, t, chars, colors, skip)
  local tick = math.floor(t * 3)
  local seed = state.seed
  local pool = state.pool
  local poolSize = state.poolSize
  local hash = model.hash
  local tickPart = tick * 83492791
  local seedPart = seed * 2654435761
  local MOD = 2147483647
  local headColor = palette.screenHead or palette.levels[1]
  local bodyByRow = state.bodyByRow
  if bodyByRow == nil or state.bodyByRowPalette ~= palette or state.bodyByRowRows ~= rows then
    local shades = palette.screenBodyShades or palette.bodyShades or palette.levels
    local shadeN = #shades
    bodyByRow = {}
    for r = 1, rows do
      local idx = (hash(r, 91, 0, 17) % shadeN) + 1
      bodyByRow[r] = shades[idx] or palette.levels[2]
    end
    state.bodyByRow = bodyByRow
    state.bodyByRowPalette = palette
    state.bodyByRowRows = rows
  end
  local glyphIndex = state.glyphIndex
  local glyphStamp = state.glyphStamp
  local skipR0, skipR1, skipC0, skipC1
  if skip then
    skipR0, skipR1, skipC0, skipC1 = skip.r0, skip.r1, skip.c0, skip.c1
  end
  for col = 1, cols do
    local c = state.columns[col]
    if c.active then
      local pos = (c.phase + t * c.speed) % c.cycle
      local head = math.floor(pos - c.trail)
      local trail = c.trail
      local u = (col - 1) * cellW + 1
      local d0 = head - rows
      if d0 < 0 then d0 = 0 end
      local d1 = head - 1
      if d1 > trail - 1 then d1 = trail - 1 end
      local colInBand = false
      if skipR0 ~= nil then
        if cellW == 1 then
          colInBand = u >= skipC0 and u <= skipC1
        else
          colInBand = u <= skipC1 and u + 1 >= skipC0
        end
      end
      if d0 <= d1 then
        local row = head - d0
        local slot = (row - 1) * cols + col
        local rowPart = row * 19349663
        local colPart = col * 73856093
        local glyphCells = model.glyphCells
        for dist = d0, d1 do
          if not (colInBand and row >= skipR0 and row <= skipR1) then
            local idx
            if glyphStamp[slot] ~= tick then
              local x = (colPart + rowPart + tickPart + seedPart) % MOD
              x = (x * 1103515245 + 12345) % MOD
              idx = x % poolSize
              glyphIndex[slot] = idx
              glyphStamp[slot] = tick
            else
              idx = glyphIndex[slot]
            end
            local glyph = pool[idx + 1]
            local cr = chars[row]
            local co = colors[row]
            local color = dist == 0 and headColor or bodyByRow[row]
            if cellW == 2 then
              cr[u] = glyph
              co[u] = color
              if glyphCells(glyph) >= 2 then
                cr[u + 1] = ""
              else
                cr[u + 1] = " "
              end
              co[u + 1] = color
            else
              cr[u] = glyph
              co[u] = color
            end
          end
          row = row - 1
          slot = slot - cols
          rowPart = rowPart - 19349663
        end
      end
    end
  end
  return bodyByRow
end

local function rand01(a, b, c, seed)
  return (model.hash(a, b, c, seed) % 10000) / 10000
end

local function clockKey(col, row)
  return col .. ":" .. row
end

local function clockCellPos(cell, t, layout)
  if cell.arrive <= 0 or t >= cell.t0 + cell.arrive then
    return cell.col, cell.row
  end
  local pr = model.clamp((t - cell.t0) / cell.arrive, 0, 1)
  local rowF = cell.startRow + (cell.row - cell.startRow) * pr
  local colF = cell.col + cell.ox * (1 - pr) * (1 - pr)
    + math.sin(t * 3 + cell.seed) * 0.55 * (1 - pr)
  return colF, rowF
end

local function clearClockState(clock)
  clock.sigCols = nil
  clock.sigRows = nil
  clock.sigUnitCols = nil
  clock.sigStartCol = nil
  clock.sigTopRow = nil
  clock.sigDigitCols = nil
  clock.sigColonCols = nil
  clock.sigClockRows = nil
  clock.timeStr = nil
  clock.cachedTimeStr = nil
  clock.hour = nil
  clock.min = nil
  clock.sec = nil
  clock.colonOn = nil
  clock.cells = {}
  clock.slotCells = nil
  clock.released = {}
  clock.static = nil
  clock.dateText = nil
  clock.dateStart = nil
  clock.dateYear = nil
  clock.dateMonth = nil
  clock.dateDay = nil
  clock.dateWday = nil
end

local function slotStartCol(layout, slot)
  local d, c = layout.clockDigitCols, layout.clockColonCols
  local base = layout.clockStartCol
  if slot == 1 then return base end
  if slot == 2 then return base + d end
  if slot == 3 then return base + 2 * d end
  if slot == 4 then return base + 2 * d + c end
  if slot == 5 then return base + 3 * d + c end
  if slot == 6 then return base + 4 * d + c end
  if slot == 7 then return base + 4 * d + 2 * c end
  return base + 5 * d + 2 * c
end

local function eachSlotTarget(slot, ch, colonOn, layout, callback)
  if ch == ":" then
    if not colonOn then return end
    local mask = model.clockGlyphMask(":", layout.clockColonCols, layout.clockRows)
    local cursor = slotStartCol(layout, slot)
    for r = 1, layout.clockRows do
      local row = mask[r]
      local targetRow = layout.clockTopRow + r - 1
      for c = 1, layout.clockColonCols do
        if row[c] then callback(cursor + c - 1, targetRow) end
      end
    end
  else
    local mask = model.clockGlyphMask(ch, layout.clockDigitCols, layout.clockRows)
    local cursor = slotStartCol(layout, slot)
    for r = 1, layout.clockRows do
      local row = mask[r]
      local targetRow = layout.clockTopRow + r - 1
      for c = 1, layout.clockDigitCols do
        if row[c] then callback(cursor + c - 1, targetRow) end
      end
    end
  end
end

-- Update the clock mask diff and its falling/locked cells. Returns the
-- current pulse (0..1) since the latest clock change for the flash colour.
local function syncClock(clock, now, layout, animTime, animate, seed)
  if type(clock.cells) ~= "table" then clock.cells = {} end
  if type(clock.released) ~= "table" then clock.released = {} end
  if clock.sigCols ~= layout.cols or clock.sigRows ~= layout.rows
    or clock.sigUnitCols ~= layout.unitCols or clock.sigStartCol ~= layout.clockStartCol
    or clock.sigTopRow ~= layout.clockTopRow or clock.sigDigitCols ~= layout.clockDigitCols
    or clock.sigColonCols ~= layout.clockColonCols or clock.sigClockRows ~= layout.clockRows then
    clearClockState(clock)
    clock.sigCols = layout.cols
    clock.sigRows = layout.rows
    clock.sigUnitCols = layout.unitCols
    clock.sigStartCol = layout.clockStartCol
    clock.sigTopRow = layout.clockTopRow
    clock.sigDigitCols = layout.clockDigitCols
    clock.sigColonCols = layout.clockColonCols
    clock.sigClockRows = layout.clockRows
  end
  local hour = math.floor(tonumber(now.hour) or 0) % 24
  local min = math.floor(tonumber(now.min) or 0) % 60
  local sec = math.floor(tonumber(now.sec) or 0) % 60
  if clock.cachedTimeStr == nil or clock.hour ~= hour or clock.min ~= min or clock.sec ~= sec then
    clock.hour = hour
    clock.min = min
    clock.sec = sec
    clock.cachedTimeStr = string.format("%02d:%02d:%02d", hour, min, sec)
  end
  local timeStr = clock.cachedTimeStr
  local year = tonumber(now.year) or 1970
  local month = tonumber(now.month) or 1
  local day = tonumber(now.day) or 1
  local wday = tonumber(now.wday) or 2
  if clock.dateText == nil or clock.dateYear ~= year or clock.dateMonth ~= month
    or clock.dateDay ~= day or clock.dateWday ~= wday then
    clock.dateYear = year
    clock.dateMonth = month
    clock.dateDay = day
    clock.dateWday = wday
    clock.dateText = M.dateTag(now)
    clock.dateStart = animTime
    clock.dateSeed = (clock.dateSeed or 0) + 1
  end
  if not animate then
    if clock.static ~= true or clock.timeStr ~= timeStr then
      local targets = model.clockTargets(timeStr, layout, true)
      local cells = {}
      for _, t in ipairs(targets) do
        cells[clockKey(t.col, t.row)] = {
          col = t.col,
          row = t.row,
          slot = t.slot,
          t0 = -1e9,
          arrive = 0,
          startRow = t.row,
          ox = 0,
          seed = rand01(t.col, t.row, 1, seed) * 1000,
          glyphSeed = model.hash(t.col, t.row, 2, seed) % 997,
        }
      end
      clock.cells = cells
      clock.slotCells = nil
      clock.released = {}
      clock.timeStr = timeStr
      clock.colonOn = true
      clock.static = true
      clock.tickAnim = animTime
    end
    return 0
  end
  local colonOn = (sec % 2) == 0
  if clock.static ~= false or clock.timeStr ~= timeStr or clock.colonOn ~= colonOn then
    if clock.static ~= false then
      clock.cells = {}
      clock.released = {}
      clock.slotCells = {}
      clock.static = false
    elseif type(clock.slotCells) ~= "table" then
      clock.slotCells = {}
    end
    local changedSlot = {}
    if clock.timeStr == nil then
      for i = 1, #timeStr do changedSlot[i] = true end
    else
      for i = 1, #timeStr do
        if timeStr:sub(i, i) ~= clock.timeStr:sub(i, i) then changedSlot[i] = true end
      end
      if clock.colonOn ~= colonOn then
        changedSlot[3] = true
        changedSlot[6] = true
      end
    end
    local epoch = (clock.epoch or 0) + 1
    clock.epoch = epoch
    local newCells = {}
    -- Only the slots whose character changed are released and rebuilt; the
    -- rest of the clock stays locked in place.
    for slot = 1, #timeStr do
      if changedSlot[slot] then
        local oldList = clock.slotCells[slot]
        if oldList then
          for _, cell in ipairs(oldList) do
            if clock.cells[cell.key] == cell then clock.cells[cell.key] = nil end
            local colF, rowF = clockCellPos(cell, animTime, layout)
            local c0 = model.clamp(math.floor(colF + 0.5), 1, layout.unitCols)
            local r0 = model.clamp(math.floor(rowF + 0.5), 1, layout.rows)
            local h1 = model.hash(cell.col, cell.row, epoch, seed + 31)
            local h2 = model.hash(cell.col, cell.row, epoch, seed + 59)
            clock.released[#clock.released + 1] = {
              col = c0,
              row = r0,
              t0 = animTime,
              vx = ((h1 % 1000) / 1000 - 0.5) * 60 / layout.unitW,
              vy0 = -(20 + (h2 % 1000) / 1000 * 60) / layout.linePx,
              seed = cell.seed or (h1 % 1000),
              glyphSeed = cell.glyphSeed or (h1 % 997),
            }
          end
        end
        local slotList = {}
        clock.slotCells[slot] = slotList
        local ch = timeStr:sub(slot, slot)
        eachSlotTarget(slot, ch, colonOn, layout, function(col, row)
          local key = clockKey(col, row)
          if clock.cells[key] == nil then
            local r1 = rand01(col, row, epoch, seed + 17)
            local r2 = rand01(col, row, epoch, seed + 37)
            local r3 = rand01(col, row, epoch, seed + 71)
            local cell = {
              key = key,
              col = col,
              row = row,
              slot = slot,
              t0 = animTime,
              arrive = 0.30 + r1 * 0.35,
              startRow = -(1 + r2 * 6) - r3 * 0.35 * layout.rows,
              ox = (r2 - 0.5) * 10,
              seed = r3 * 1000,
              glyphSeed = model.hash(col, row, epoch, seed + 113) % 997,
            }
            clock.cells[key] = cell
            slotList[#slotList + 1] = cell
            newCells[#newCells + 1] = cell
          end
        end)
      end
    end
    -- lock contiguous horizontal runs together: the whole stroke segment
    -- lights up when its last glyph lands (keeps label runs bounded)
    local byRow = {}
    for _, cell in ipairs(newCells) do
      local list = byRow[cell.row]
      if not list then list = {}; byRow[cell.row] = list end
      list[#list + 1] = cell
    end
    for _, list in pairs(byRow) do
      table.sort(list, function(a, b) return a.col < b.col end)
      local i = 1
      while i <= #list do
        local j = i
        local maxLock = list[i].t0 + list[i].arrive
        while j < #list and list[j + 1].col == list[j].col + 1 do
          j = j + 1
          local lk = list[j].t0 + list[j].arrive
          if lk > maxLock then maxLock = lk end
        end
        for k = i, j do list[k].lockAt = maxLock end
        i = j + 1
      end
    end
    clock.timeStr = timeStr
    clock.colonOn = colonOn
    clock.static = false
    clock.tickAnim = animTime
  end
  -- prune released particles in place
  local released = clock.released
  local count = #released
  if count > 0 then
    local write = 0
    for i = 1, count do
      local rel = released[i]
      if animTime - rel.t0 < 1.0 then
        write = write + 1
        released[write] = rel
      end
    end
    for i = write + 1, count do released[i] = nil end
  end
  local tickAge = animTime - (clock.tickAnim or -10)
  if tickAge < 0 then tickAge = 0 end
  return math.exp(-4 * tickAge)
end

local function lockedGlyph(cell, pool, poolN, t, seed)
  local period = cell.glyphPeriod
  local offset = cell.glyphOffset
  if period == nil or cell.glyphOffsetSeed ~= seed then
    period = 0.5 + ((cell.glyphSeed or 0) % 250) / 100
    offset = ((model.hash(cell.col, cell.row, 3, seed) % 1000) / 1000) * period
    cell.glyphPeriod = period
    cell.glyphOffset = offset
    cell.glyphOffsetSeed = seed
    cell.glyphEpoch = nil
  end
  local epoch = math.floor((t + offset) / period)
  if cell.glyphEpoch ~= epoch or cell.glyphPool ~= pool then
    cell.glyphEpoch = epoch
    cell.glyphPool = pool
    cell.glyphCached = pool[model.hash(cell.col, cell.row, epoch, seed + 101) % poolN + 1]
  end
  return cell.glyphCached
end

-- Write a one-unit glyph into the screen grid, clearing whichever half of a
-- wide background glyph may have occupied this unit.
local function setUnit(chars, colors, row, col, glyph, color, blank)
  if row < 1 or row > #chars then return end
  local cr = chars[row]
  if col < 1 or col > #cr then return end
  local co = colors[row]
  if cr[col] == "" and col > 1 then
    cr[col - 1] = blank
    co[col - 1] = nil
  end
  if col + 1 <= #cr and cr[col + 1] == "" then
    cr[col + 1] = blank
    co[col + 1] = nil
  end
  cr[col] = glyph
  co[col] = color
end

local function overlayClock(clock, layout, palette, clockPool, chars, colors, bodyByRow, t, pulse, animate, seed)
  local poolN = #clockPool
  local clockColor = pulse > 0.45 and palette.clockFlash or palette.clock
  local clockTop = layout.clockTopRow
  local clockBottom = clockTop + layout.clockRows - 1
  local dropTick = math.floor(t * 6)
  for _, cell in pairs(clock.cells) do
    local lockAt = cell.lockAt or (cell.t0 + cell.arrive)
    if not animate or t >= lockAt then
      local glyph = lockedGlyph(cell, clockPool, poolN, t, seed)
      setUnit(chars, colors, cell.row, cell.col, glyph, clockColor, " ")
    elseif t >= cell.t0 + cell.arrive then
      local idx = model.hash(cell.col, cell.row, dropTick, seed + 251) % poolN + 1
      local inBand = cell.row >= clockTop and cell.row <= clockBottom
      local color = inBand and clockColor or (bodyByRow[cell.row] or palette.levels[2])
      setUnit(chars, colors, cell.row, cell.col, clockPool[idx], color, " ")
    else
      local colF, rowF = clockCellPos(cell, t, layout)
      local col = math.floor(colF + 0.5)
      local row = math.floor(rowF + 0.5)
      if col >= 1 and col <= layout.unitCols then
        for tr = 0, 2 do
          local rr = row - tr
          if rr >= 1 and rr <= layout.rows then
            local idx = model.hash(cell.col, cell.row, dropTick + tr, seed + 211 + tr) % poolN + 1
            local inBand = rr >= clockTop and rr <= clockBottom
            local color = inBand and clockColor or (bodyByRow[rr] or palette.levels[2])
            setUnit(chars, colors, rr, col, clockPool[idx], color, " ")
          end
        end
      end
    end
  end
  local gravity = 520 / layout.linePx
  for _, rel in ipairs(clock.released) do
    local age = t - rel.t0
    if age >= 0 and age < 1.0 then
      local rowF = rel.row + rel.vy0 * age + 0.5 * gravity * age * age
      local colF = rel.col + rel.vx * age
      local row = math.floor(rowF + 0.5)
      local col = math.floor(colF + 0.5)
      if row >= 1 and row <= layout.rows and col >= 1 and col <= layout.unitCols then
        local h = model.hash(rel.glyphSeed or 0, dropTick, 0, seed + 313)
        local inBand = row >= clockTop and row <= clockBottom
        local color = inBand and clockColor or (bodyByRow[row] or palette.levels[2])
        setUnit(chars, colors, row, col, clockPool[h % poolN + 1], color, " ")
      end
    end
  end
end

local function decodeDateText(text, pool, poolN, tick, seed)
  local chars = model.splitUtf8(text)
  local out = {}
  for i = 1, #chars do
    local ch = chars[i]
    if ch == " " then
      out[i] = " "
    else
      out[i] = pool[model.hash(i, tick, 7, seed) % poolN + 1]
    end
  end
  return table.concat(out)
end

function M.screenTree(view, data)
  data = type(data) == "table" and data or {}
  local width = tonumber(data.width) or 1920
  local height = tonumber(data.height) or 1080
  local alphabet = model.normalizeAlphabet(view.rain_alphabet)
  local cellW = model.cellWidth(alphabet)
  local font = model.fontFor(alphabet, view.font)
  local em = model.cellEm(font)
  local showClock = view.show_clock ~= false
  local animate = data.animate ~= false
  local cellPxEst = model.clamp(
    math.floor(height * model.SCREEN_CELL_SCALE),
    model.SCREEN_MIN_CELL_PX, model.SCREEN_MAX_CELL_PX
  )
  local datePx = model.clamp(math.floor(cellPxEst * 0.95), 12, 20)
  local dateH = math.ceil(datePx * 1.2)
  local footerH = showClock and dateH or 0
  local layout = model.screenLayout(width, height, cellW, em, footerH)
  local palette = screenPalette(view)
  local seed = model.DEFAULT_SEED + layout.cols * 17 + layout.rows * 31
  local state = screenState(layout.cols, layout.rows, alphabet, view.rain_glyphs, seed)
  local t = tonumber(data.animTime) or 0
  local blank = " "
  local gridChars, gridColors = screenGrid(layout.rows, layout.unitCols, blank)
  local clockSkip = nil
  if showClock then
    clockSkip = {
      r0 = layout.clockTopRow,
      r1 = layout.clockTopRow + layout.clockRows - 1,
      c0 = layout.clockStartCol,
      c1 = layout.clockStartCol + layout.clockTotalCols - 1,
    }
  end
  local bodyByRow = fillScreenRain(
    state, layout.rows, layout.cols, cellW, palette, t, gridChars, gridColors, clockSkip
  )

  local now = type(data.now) == "table" and data.now or M.nowTable()
  local clock = type(data.clock) == "table" and data.clock or {}
  local contentWidth = layout.contentW
  local rootProps = {
    fill = "surface",
    flexGrow = 1,
    paddingH = layout.padX,
    paddingV = layout.padY,
    gap = 0,
    align = "center",
    justify = "start",
    onClick = "onScreenDismiss",
  }
  -- Focusable invisible input: any key (or Enter) dismisses the saver.
  local dismissInput = ui.input({
    width = 1,
    height = 1,
    opacity = 0,
    frameVisible = false,
    focus = true,
    submitOnEnter = true,
    onChange = "onScreenDismiss",
    onSubmit = "onScreenDismiss",
  })

  if not showClock then
    if clock.sig ~= nil then clearClockState(clock) end
    local nodes = {}
    for r = 1, layout.rows do
      nodes[r] = renderRow(view, gridChars[r], gridColors[r], layout.cellPx, font, blank, nil, nil, layout.linePx)
    end
    return ui.column(rootProps, {
      ui.column({ width = contentWidth, gap = 0, align = "start" }, nodes),
      dismissInput,
    })
  end

  local pulse = syncClock(clock, now, layout, t, animate, seed)
  local clockPool = screenClockPool(view.rain_glyphs, font)
  overlayClock(clock, layout, palette, clockPool, gridChars, gridColors, bodyByRow, t, pulse, animate, seed)

  -- date row: random symbols decode into the real date, just below the clock
  local dateText = clock.dateText or M.dateTag(now)
  local dateDisplay = dateText
  local dateColor = palette.date
  if animate then
    local age = t - (clock.dateStart or -10)
    if age < 0.7 then
      dateDisplay = decodeDateText(dateText, clockPool, #clockPool, math.floor(t * 8), seed + 401)
      dateColor = palette.levels[2]
    elseif age < 1.0 then
      dateColor = palette.clockFlash
    end
  end
  local dateRow = ui.row({ width = contentWidth, height = dateH, justify = "center", align = "center" }, {
    label(view, { text = dateDisplay, fontSize = datePx, color = dateColor, fontFamily = font }),
  })
  local screenWeights = {
    [palette.screenHead or palette.levels[1]] = "bold",
  }

  local children = {}
  for r = 1, layout.rows do
    if r == layout.dateRow then
      children[#children + 1] = dateRow
    end
    children[#children + 1] = renderRow(view, gridChars[r], gridColors[r], layout.cellPx, font, blank, nil, nil, layout.linePx, screenWeights)
  end
  if layout.dateRow > layout.rows then
    children[#children + 1] = dateRow
  end
  return ui.column(rootProps, {
    ui.column({ width = contentWidth, gap = 0, align = "start" }, children),
    dismissInput,
  })
end

function M.cardTree(view, data)
  data = type(data) == "table" and data or {}
  local alphabet = model.normalizeAlphabet(view.rain_alphabet)
  local cellW = model.cellWidth(alphabet)
  local font = model.fontFor(alphabet, view.font)
  local em = model.cellEm(font)
  local layout = model.cardLayout(view.width, cellW, em)
  local palette = screenPalette(view)
  local state = model.newState(layout.cols, layout.rows, {
    alphabet = alphabet,
    glyphs = view.rain_glyphs,
    density = CARD_DENSITY,
    seed = model.DEFAULT_SEED + 101,
  })
  local t = tonumber(data.animTime) or 0
  local blank = model.blankCell(cellW)
  local gridChars, gridColors = newGrid(layout.rows, layout.cols, blank)
  fillRain(state, layout.rows, layout.cols, cellW, palette, t, gridChars, gridColors)
  local nodes = {}
  local rowHeight = math.max(10, math.floor(layout.rainPx * 1.25))
  for rowIndex = 1, layout.rows do
    nodes[rowIndex] = renderRow(view, gridChars[rowIndex], gridColors[rowIndex], layout.rainPx, font, blank, nil, nil, rowHeight)
  end
  local rainBlock = ui.column({ gap = 0, align = "start", width = layout.contentW }, nodes)

  local children = {}
  if view.show_header ~= false then
    local fps = model.clamp(math.floor(tonumber(view.fps) or 6), 1, 30)
    children[#children + 1] = mono.header(view, mono.tr("title"), string.format("%d FPS", fps))
  end
  children[#children + 1] = rainBlock
  return mono.card(view, children)
end

return M
