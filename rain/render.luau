--!nonstrict
-- maximrock/rain renderer: dense classic matrix rain for the fullscreen layer
-- and the desktop card; the fullscreen layer assembles a 7x9 glyph-mosaic
-- clock in the bottom-right corner from falling symbols.

local model = require("./rain.luau")
local mono = require("./lib/mono_ascii.luau")

local M = {}

local SCREEN_DENSITY = 1.0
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

local function isBlankCell(ch, blank)
  return ch == nil or ch == "" or ch == " " or ch == "　" or ch == blank
end

-- Build one ui.row from a range of a grid row. Spaces are merged into the
-- previous colour run so a row needs only a few labels.
local function renderRow(view, cells, colors, fontSize, font, blank, from, to, rowHeight, weight)
  local first = from or 1
  local last = to or #cells
  local base = "on_surface"
  local runs = {}
  local currentColor = nil
  local currentText = {}
  local lastColor = base
  -- Start from the first visible glyph colour so leading blanks do not need
  -- a separate label.
  for i = first, last do
    if not isBlankCell(cells[i], blank) and colors[i] ~= nil then
      lastColor = colors[i]
      break
    end
  end
  for i = first, last do
    local ch = cells[i] or blank
    local blankish = isBlankCell(ch, blank)
    local col = colors[i]
    if not blankish and col ~= nil then lastColor = col end
    local useColor = lastColor or base
    if currentColor == nil then currentColor = useColor end
    if useColor ~= currentColor then
      if #currentText > 0 then
        runs[#runs + 1] = label(view, {
          text = table.concat(currentText),
          fontSize = fontSize,
          color = currentColor,
          fontFamily = font,
          fontWeight = weight,
        })
      end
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
      fontFamily = font,
      fontWeight = weight,
    })
  end
  if #runs == 0 then
    runs[1] = label(view, { text = blank or " ", fontSize = fontSize, color = base, fontFamily = font, fontWeight = weight })
  end
  local rowProps = { gap = 0, align = "center", justify = "start" }
  if rowHeight and rowHeight > 0 then rowProps.height = rowHeight end
  return ui.row(rowProps, runs)
end

local function screenPalette(view)
  return model.palette(view, mono.withAlpha)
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

-- Fill rain by columns: every active column writes its vertical stream of
-- glyphs, with a bright head, green body and dark tail (neo-style).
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

-- Build the 9 clock rows: settled cells hold static halfwidth matrix glyphs
-- shaped into digits; during assembly a stream sweeps down each digit and
-- its glyphs lock into mask cells as the stream tail passes.
local function buildClockNodes(view, data, palette, maskRows, clockPool, clockFont, fontSize, rowHeight, seed, slotStart, colonDim)
  local nodes = {}
  local poolN = #clockPool
  local animTime = tonumber(data.animTime)
  local streamTick = math.floor((animTime or 0) * 6)
  for rr = 1, model.CLOCK_ROWS do
    local cells, colors = {}, {}
    for c = 1, model.CLOCK_COLS do cells[c] = " "; colors[c] = nil end
    local maskRow = maskRows[rr]
    for slotIndex, slot in ipairs(model.CLOCK_SLOTS) do
      local startT = slotStart and slotStart[slotIndex]
      local forming = false
      local head, tail = 0, 0
      if startT ~= nil and animTime ~= nil then
        local lt = animTime - startT
        if lt < model.CLOCK_FORM_SECONDS then
          forming = true
          head = lt * model.CLOCK_SPEED
          tail = head - model.CLOCK_TRAIL
        end
      end
      for x = 0, 6 do
        local c = slot.col + x
        if forming then
          if rr <= tail then
            if maskRow[c] then
              cells[c] = clockPool[model.hash(c, rr, 0, seed + 777) % poolN + 1]
              colors[c] = palette.clock
            end
          elseif rr <= head then
            cells[c] = clockPool[model.hash(c, rr, streamTick, seed + 91) % poolN + 1]
            colors[c] = (rr == math.floor(head)) and palette.streamHead or palette.streamBody
          end
        elseif maskRow[c] then
          cells[c] = clockPool[model.hash(c, rr, 0, seed + 777) % poolN + 1]
          colors[c] = palette.clock
        end
      end
    end
    if maskRow[model.COLON_COL] then
      cells[model.COLON_COL] = clockPool[model.hash(model.COLON_COL, rr, 0, seed + 777) % poolN + 1]
      colors[model.COLON_COL] = colonDim and palette.colonDim or palette.colon
    end
    nodes[rr] = renderRow(view, cells, colors, fontSize, clockFont, " ", nil, nil, rowHeight, "bold")
  end
  return nodes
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
  local cellPxEst = model.clamp(math.floor(height * 0.030), 14, 32)
  local datePx = model.clamp(math.floor(cellPxEst * 0.45), 9, 14)
  local footerH = showClock and math.ceil(datePx * 1.6) or 0
  local layout = model.screenLayout(width, height, cellW, em, footerH)
  local palette = screenPalette(view)
  local seed = model.DEFAULT_SEED + layout.cols * 17 + layout.rows * 31
  local state = model.newState(layout.cols, layout.rows, {
    alphabet = alphabet,
    glyphs = view.rain_glyphs,
    density = SCREEN_DENSITY,
    seed = seed,
  })
  local t = tonumber(data.animTime) or 0
  local blank = model.blankCell(cellW)
  local gridChars, gridColors = newGrid(layout.rows, layout.cols, blank)
  fillRain(state, layout.rows, layout.cols, cellW, palette, t, gridChars, gridColors)

  local contentWidth = layout.contentW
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
      nodes[r] = renderRow(view, gridChars[r], gridColors[r], layout.cellPx, font, blank, nil, nil, layout.linePx)
    end
    return ui.column(rootProps, {
      ui.column({ width = contentWidth, gap = 0, align = "start" }, nodes),
    })
  end

  local now = type(data.now) == "table" and data.now or M.nowTable()
  local dateStr = M.dateTag(now)
  local clockText = data.clockText or M.clockText(now)
  local maskRows = model.clockMask(clockText)
  local clockPool = model.clockPool(view.rain_glyphs)
  local clockFont = model.fontFor("classic", view.font)
  local clockPx = model.clamp(math.floor(layout.cellPx * 1.45), 16, 50)
  local clockNodes = buildClockNodes(
    view, data, palette, maskRows, clockPool, clockFont, clockPx, layout.linePx, seed,
    data.slotStart, data.colonDim == true
  )

  local clockGlyphW = math.ceil(model.CLOCK_COLS * clockPx * model.cellEm(clockFont))
  local clockGap = math.ceil(model.charGap(layout.charW))
  local rightCols = math.ceil((clockGlyphW + clockGap) / layout.slotPx - 1e-9)
  rightCols = model.clamp(rightCols, 1, math.max(1, layout.cols - 8))
  local leftCols = layout.cols - rightCols
  local leftW = leftCols * layout.slotPx
  local rightW = contentWidth - leftW
  local topRows = layout.rows - model.CLOCK_ROWS

  local topNodes = {}
  for r = 1, topRows do
    topNodes[r] = renderRow(view, gridChars[r], gridColors[r], layout.cellPx, font, blank, nil, nil, layout.linePx)
  end
  local topColumn = ui.column({ width = contentWidth, gap = 0, align = "start" }, topNodes)

  local bottomLeftNodes = {}
  for r = topRows + 1, layout.rows do
    bottomLeftNodes[#bottomLeftNodes + 1] = renderRow(
      view, gridChars[r], gridColors[r], layout.cellPx, font, blank, 1, leftCols, layout.linePx
    )
  end
  local leftColumn = ui.column({ width = leftW, gap = 0, align = "start" }, bottomLeftNodes)
  local clockColumn = ui.column({ width = rightW, gap = 0, align = "end" }, clockNodes)
  local bottomRow = ui.row({ width = contentWidth, gap = 0, align = "start" }, { leftColumn, clockColumn })

  local footer = ui.row({ width = contentWidth, justify = "end" }, {
    label(view, { text = dateStr, fontSize = datePx, color = palette.date, fontFamily = clockFont }),
  })
  return ui.column(rootProps, { topColumn, bottomRow, footer })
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
