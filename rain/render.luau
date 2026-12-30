--!nonstrict
-- maximrock/rain renderer: character-grid rain for the fullscreen layer and
-- the desktop card; the fullscreen layer also assembles a 7x9 block clock in
-- the top-right corner from falling glyphs.

local model = require("./rain.luau")
local mono = require("./lib/mono_ascii.luau")

local M = {}

local SCREEN_DENSITY = 0.28
local CARD_DENSITY = 0.52
local CLOCK_FORM_SECONDS = 0.9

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

function M.clockDigits(text)
  return {
    text:sub(1, 1),
    text:sub(2, 2),
    text:sub(4, 4),
    text:sub(5, 5),
  }
end

function M.dateTag(t)
  local day = tonumber(t and t.day) or 1
  local month = tonumber(t and t.month) or 1
  local year = tonumber(t and t.year) or 1970
  local week = model.isoWeek(t)
  return string.format("[ %s %02d.%02d.%04d · %s %d ]",
    weekdayText(t and t.wday), day, month, year, mono.tr("week_word"), week)
end

-- Build one ui.row from a range of a character grid row. Spaces are merged
-- into the previous colour run so a row needs only a few labels.
local function renderRow(view, chars, colors, fontSize, from, to)
  local first = from or 1
  local last = to or #chars
  local base = "on_surface"
  local runs = {}
  local currentColor = nil
  local currentText = {}
  local lastColor = base
  for i = first, last do
    local ch = chars[i]
    local col = colors[i]
    if ch ~= " " and ch ~= "" and col ~= nil then lastColor = col end
    local useColor = col or lastColor or base
    if currentColor == nil then currentColor = useColor end
    if useColor ~= currentColor then
      runs[#runs + 1] = label(view, {
        text = table.concat(currentText),
        fontSize = fontSize,
        color = currentColor,
      })
      currentColor = useColor
      currentText = {}
    end
    currentText[#currentText + 1] = ch
  end
  if #currentText > 0 then
    runs[#runs + 1] = label(view, {
      text = table.concat(currentText),
      fontSize = fontSize,
      color = currentColor or base,
    })
  end
  if #runs == 0 then
    runs[1] = label(view, { text = " ", fontSize = fontSize, color = base })
  end
  return ui.row({ gap = 0, align = "center", justify = "start" }, runs)
end

local function screenPalette(view)
  return model.palette(view, mono.withAlpha)
end

local function newGrid(rows, totalChars)
  local chars, colors = {}, {}
  for r = 1, rows do
    local cr, co = {}, {}
    for i = 1, totalChars do cr[i] = " "; co[i] = nil end
    chars[r] = cr
    colors[r] = co
  end
  return chars, colors
end

-- Fill rain by active columns (a frame never scans every screen cell).
local function fillRain(state, rows, cols, cellW, totalChars, palette, t, chars, colors)
  local tick = math.floor(t * 3)
  for col = 1, cols do
    local c = state.columns[col]
    if c.active then
      local pos = (c.phase + t * c.speed) % c.cycle
      local head = math.floor(pos - c.trail)
      local x = (col - 1) * cellW + 1
      for dist = 0, c.trail - 1 do
        local row = head - dist
        if row >= 1 and row <= rows then
          local idx = model.hash(col, row, tick, state.seed) % state.poolSize + 1
          local glyph = state.pool[idx]
          local color = model.levelColor(palette, math.min(dist + 1, model.LEVELS) - 1)
          local cr = chars[row]
          local co = colors[row]
          cr[x] = glyph
          co[x] = color
          if cellW == 2 and x + 1 <= totalChars then co[x + 1] = color end
        end
      end
    end
  end
end

-- One row of the 37x9 clock block as char/color arrays.
local function buildClockRow(data, palette, clockState, maskRows, rr)
  local chars, colors = {}, {}
  for i = 1, model.CLOCK_COLS do chars[i] = " "; colors[i] = nil end
  local maskRow = maskRows[rr]
  local digits = data.clockDigits or M.clockDigits(data.clockText or "00:00")
  local starts = data.slotStart or {}
  for slotIndex, slot in ipairs(model.CLOCK_SLOTS) do
    local startT = starts[slotIndex]
    local progress = 1
    if data.animTime ~= nil and startT ~= nil then
      progress = model.clamp((data.animTime - startT) / CLOCK_FORM_SECONDS, 0, 1)
    end
    local formedRow = math.floor(progress * (model.CLOCK_ROWS + 3)) - 1
    local animating = progress < 1
    for x = 1, 7 do
      local c = slot.col + x - 1
      local ch = maskRow[c]
      if ch == "█" and (not animating or rr <= formedRow) then
        chars[c] = "█"
        colors[c] = palette.clock
      elseif animating then
        local g, level = model.cellAt(clockState, c, rr, data.animTime or 0)
        if g ~= nil then
          chars[c] = g
          colors[c] = model.levelColor(palette, level - 1)
        end
      end
    end
  end
  if maskRow[model.COLON_COL] == "█" then
    chars[model.COLON_COL] = "█"
    colors[model.COLON_COL] = data.colonDim and palette.colonDim or palette.colon
  end
  return chars, colors
end

local function clockColumn(view, data, palette, clockPx, datePx, dateStr, clockState, maskRows, width)
  local nodes = {}
  for rr = 1, model.CLOCK_ROWS do
    local chars, colors = buildClockRow(data, palette, clockState, maskRows, rr)
    nodes[rr] = renderRow(view, chars, colors, clockPx)
  end
  local matrix = ui.column({ gap = 0, align = "end" }, nodes)
  local gap = math.max(2, math.floor(clockPx * 0.25))
  local dateRow = ui.row({ width = width, justify = "end" }, {
    label(view, { text = dateStr, fontSize = datePx, color = palette.date }),
  })
  return ui.column({ width = width, align = "end", gap = gap }, { matrix, dateRow })
end

function M.screenTree(view, data)
  data = type(data) == "table" and data or {}
  local width = tonumber(data.width) or 1920
  local height = tonumber(data.height) or 1080
  local alphabet = model.normalizeAlphabet(view.rain_alphabet)
  local cellW = model.cellWidth(alphabet)
  local layout = model.screenLayout(width, height, cellW)
  local palette = screenPalette(view)
  local seed = model.DEFAULT_SEED + layout.cols * 17 + layout.rows * 31
  local state = model.newState(layout.cols, layout.rows, {
    alphabet = alphabet,
    glyphs = view.rain_glyphs,
    density = SCREEN_DENSITY,
    seed = seed,
  })
  local t = tonumber(data.animTime) or 0
  local gridChars, gridColors = newGrid(layout.rows, layout.totalChars)
  fillRain(state, layout.rows, layout.cols, cellW, layout.totalChars, palette, t, gridChars, gridColors)

  local showClock = view.show_clock ~= false
  local contentWidth = layout.cols * layout.slotPx
  local rootProps = {
    fill = "surface",
    flexGrow = 1,
    paddingH = layout.padX,
    paddingV = layout.padY,
    gap = 0,
    align = "center",
    justify = "start",
  }

  if not showClock then
    local nodes = {}
    for r = 1, layout.rows do
      nodes[r] = renderRow(view, gridChars[r], gridColors[r], layout.cellPx)
    end
    return ui.column(rootProps, {
      ui.column({ width = contentWidth, gap = 0, align = "start" }, nodes),
    })
  end

  local now = type(data.now) == "table" and data.now or M.nowTable()
  local dateStr = M.dateTag(now)
  local maskRows = model.clockMask(data.clockText or M.clockText(now))
  local clockState = model.newState(model.CLOCK_COLS, model.CLOCK_ROWS, {
    alphabet = alphabet,
    glyphs = view.rain_glyphs,
    density = 0.55,
    seed = seed + 777,
  })
  local clockPx = model.clamp(math.floor(height * 0.014), 10, 20)
  local datePx = model.clamp(math.floor(clockPx * 0.85), 8, 16)
  local clockWidthPx = math.ceil(model.CLOCK_COLS * clockPx * model.CHAR_EM)
  local clockColWidth = clockWidthPx + math.ceil(clockPx * 0.8)
  local rightCols = math.ceil((clockColWidth + layout.slotPx) / layout.slotPx)
  rightCols = model.clamp(rightCols, 1, layout.cols - 8)
  local topCols = layout.cols - rightCols
  local leftW = topCols * layout.slotPx
  local rightW = rightCols * layout.slotPx
  local estClockH = model.CLOCK_ROWS * clockPx * 1.28 + datePx * 1.3 + clockPx * 0.8
  local estRainLine = layout.cellPx * 1.28
  local topRows = model.clamp(math.ceil(estClockH / estRainLine), 6, math.max(6, layout.rows - 8))

  local topCharts, topColors = {}, {}
  local leftTopNodes = {}
  for r = 1, topRows do
    leftTopNodes[r] = renderRow(view, gridChars[r], gridColors[r], layout.cellPx, 1, topCols * cellW)
  end
  local leftTop = ui.column({ width = leftW, gap = 0, align = "start" }, leftTopNodes)
  local clock = clockColumn(view, data, palette, clockPx, datePx, dateStr, clockState, maskRows, rightW)
  local topArea = ui.row({ width = contentWidth, gap = 0, align = "start" }, { leftTop, clock })

  local bottomNodes = {}
  for r = topRows + 1, layout.rows do
    bottomNodes[#bottomNodes + 1] = renderRow(view, gridChars[r], gridColors[r], layout.cellPx)
  end
  local bottomArea = ui.column({ width = contentWidth, gap = 0, align = "start" }, bottomNodes)
  return ui.column(rootProps, { topArea, bottomArea })
end

function M.cardTree(view, data)
  data = type(data) == "table" and data or {}
  local alphabet = model.normalizeAlphabet(view.rain_alphabet)
  local cellW = model.cellWidth(alphabet)
  local layout = model.cardLayout(view.width, cellW)
  local palette = screenPalette(view)
  local state = model.newState(layout.cols, layout.rows, {
    alphabet = alphabet,
    glyphs = view.rain_glyphs,
    density = CARD_DENSITY,
    seed = model.DEFAULT_SEED + 101,
  })
  local t = tonumber(data.animTime) or 0
  local gridChars, gridColors = newGrid(layout.rows, layout.totalChars)
  fillRain(state, layout.rows, layout.cols, cellW, layout.totalChars, palette, t, gridChars, gridColors)
  local nodes = {}
  for rowIndex = 1, layout.rows do
    nodes[rowIndex] = renderRow(view, gridChars[rowIndex], gridColors[rowIndex], layout.rainPx)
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
