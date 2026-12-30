--!nonstrict
-- maximrock/rain model: alphabets, palettes, deterministic rain streams,
-- 7x9 clock masks and layout helpers. Pure functions (no UI, no noctalia).

local M = {}

M.EM_NOTO = 0.5
M.EM_FIRA = 0.6153846
M.CHAR_EM = M.EM_NOTO
M.NOTO_FONT = "Noto Sans Mono CJK JP"
M.FIRA_FONT = "FiraCode Nerd Font Mono"
M.CLOCK_ROWS = 9
M.CLOCK_COLS = 37
M.DEFAULT_SEED = 20261230
M.LEVELS = 3
M.CLOCK_SPEED = 10 -- rows per second of the assembling clock stream
M.CLOCK_TRAIL = 4 -- glyphs in the falling clock stream
M.CLOCK_FORM_SECONDS = (M.CLOCK_ROWS + M.CLOCK_TRAIL) / M.CLOCK_SPEED
M.LINE_NOTO = 1.25 -- forced rain row pitch (Noto natural line height is 1.5em)
M.LINE_FIRA = 1.27 -- FiraCode line height at fontSize

local function clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

M.clamp = clamp

local function splitUtf8(s)
  local out = {}
  local i, len = 1, #s
  while i <= len do
    local b = s:byte(i) or 0
    local n = 1
    if b >= 0xF0 then n = 4
    elseif b >= 0xE0 then n = 3
    elseif b >= 0xC0 then n = 2 end
    out[#out + 1] = s:sub(i, i + n - 1)
    i = i + n
  end
  return out
end

M.splitUtf8 = splitUtf8

local function utf8Codepoint(ch)
  local b1, b2, b3, b4 = ch:byte(1, 4)
  if b1 == nil then return 0 end
  if b1 < 0x80 then return b1 end
  if b1 < 0xE0 then return (b1 - 0xC0) * 0x40 + ((b2 or 0) - 0x80) end
  if b1 < 0xF0 then
    return (b1 - 0xE0) * 0x1000 + ((b2 or 0) - 0x80) * 0x40 + ((b3 or 0) - 0x80)
  end
  return (b1 - 0xF0) * 0x40000 + ((b2 or 0) - 0x80) * 0x1000
    + ((b3 or 0) - 0x80) * 0x40 + ((b4 or 0) - 0x80)
end

-- Display width of a glyph in half-cells (1 = halfwidth, 2 = fullwidth).
function M.glyphCells(ch)
  local cp = utf8Codepoint(ch)
  if cp >= 0x1100 and (
      cp <= 0x115F
      or (cp >= 0x2E80 and cp <= 0xA4CF)
      or (cp >= 0xAC00 and cp <= 0xD7A3)
      or (cp >= 0xF900 and cp <= 0xFAFF)
      or (cp >= 0xFE30 and cp <= 0xFE4F)
      or (cp >= 0xFF00 and cp <= 0xFF60)
      or (cp >= 0xFFE0 and cp <= 0xFFE6)
    ) then
    return 2
  end
  return 1
end

local function merge(list)
  local out = {}
  for _, chars in ipairs(list) do
    for _, ch in ipairs(chars) do out[#out + 1] = ch end
  end
  return out
end

-- Classic Matrix charset from neo (st3w/neo): halfwidth katakana
-- U+FF64..U+FF9F + Latin upper/lower + digits + ASCII punctuation.
local CLASSIC_LETTERS = "､･ｦｧｨｩｪｫｬｭｮｯｰｱｲｳｴｵｶｷｸｹｺｻｼｽｾｿﾀﾁﾂﾃﾄﾅﾆﾇﾈﾉﾊﾋﾌﾍﾎﾏﾐﾑﾒﾓﾔﾕﾖﾗﾘﾙﾚﾛﾜﾝ"
  .. "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
local PUNCT = [[!"#$%&'()*+,-./0123456789:;<=>?@[\]^_`{|}~]]
local TERMINAL_SYMBOLS = "0123456789$#%&@*+-=/\\|<>[]{}();:!?^~_░▒▓│─┌┐└┘├┤┬┴┼"

-- Dense halfwidth symbols for the clock mosaic (porous dots would break
-- the digit silhouette).
local CLOCK_KANA = "ｦｧｨｩｪｫｬｭｮｯｰｱｲｳｴｵｶｷｸｹｺｻｼｽｾｿﾀﾁﾂﾃﾄﾅﾆﾇﾈﾉﾊﾋﾌﾍﾎﾏﾐﾑﾒﾓﾔﾕﾖﾗﾘﾙﾚﾛﾜﾝ"
local CLOCK_LATIN = "ABCDEFGHJKLMNOPQRSTUVWXYZ"
local CLOCK_SYMBOLS = "0123456789#$%&@*+=?<>[]{}():;!^~"
local CLOCK_EXTRA = "0123456789#$%&@*+=?<>[]{}()"

local RAW = {
  classic = {
    width = 1,
    letters = CLASSIC_LETTERS,
    symbols = PUNCT,
  },
  japanese = {
    width = 2,
    letters = "あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわをんアイウエオカキクケコサシスセソタチツテトナニヌネノハヒフヘホマミムメモヤユヨラリルレロワン",
    symbols = "０１２３４５６７８９・。、「」『』",
  },
  chinese = {
    width = 2,
    letters = "天地玄黄宇宙洪荒日月盈昃辰宿列张寒来暑往秋收冬藏闰余成岁律吕调阳云腾致雨露结为霜金生丽水玉出昆冈剑号巨阙珠称夜光果珍李柰菜重芥姜海咸河淡鳞潜羽翔龙师火帝鸟官人皇始制文字乃服衣裳",
    symbols = "０１２３４５６７８９。，、；：？！《》「」【】",
  },
  latin = {
    width = 1,
    letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz",
    symbols = PUNCT,
  },
  russian = {
    width = 1,
    letters = "АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯ",
    symbols = PUNCT,
  },
  terminal = {
    width = 1,
    letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ",
    symbols = TERMINAL_SYMBOLS,
  },
  mixed = {
    width = 2,
    letters = nil,
    symbols = nil,
  },
}

local ALPHABETS = {}
local function buildAlphabets()
  for name, def in pairs(RAW) do
    if name ~= "mixed" then
      ALPHABETS[name] = {
        width = def.width,
        letters = splitUtf8(def.letters),
        symbols = splitUtf8(def.symbols),
      }
    end
  end
  local letters, symbols = {}, {}
  for name, def in pairs(RAW) do
    if name ~= "mixed" then
      table.insert(letters, ALPHABETS[name].letters)
      table.insert(symbols, ALPHABETS[name].symbols)
    end
  end
  ALPHABETS.mixed = {
    width = 2,
    letters = merge(letters),
    symbols = merge(symbols),
  }
end
buildAlphabets()

function M.normalizeAlphabet(v)
  if type(v) == "string" and ALPHABETS[v] ~= nil then return v end
  return "classic"
end

function M.normalizeGlyphs(v)
  if v == "letters" or v == "symbols" or v == "all" then return v end
  return "all"
end

function M.normalizeColor(v)
  if v == "accent" then return "accent" end
  return "classic"
end

local poolCache = {}
function M.pool(alphabet, glyphFilter)
  local name = M.normalizeAlphabet(alphabet)
  local filter = M.normalizeGlyphs(glyphFilter)
  local key = name .. ":" .. filter
  if poolCache[key] ~= nil then return poolCache[key] end
  local def = ALPHABETS[name]
  local out = {}
  if filter == "letters" then
    out = def.letters
  elseif filter == "symbols" then
    out = def.symbols
  else
    out = merge({ def.letters, def.symbols })
  end
  if #out == 0 then out = ALPHABETS.classic.letters end
  poolCache[key] = out
  return out
end

function M.cellWidth(alphabet)
  local name = M.normalizeAlphabet(alphabet)
  return ALPHABETS[name].width
end

-- Halfwidth classic glyphs for clock cells, filtered by rain_glyphs.
local clockPoolCache = {}
function M.clockPool(glyphFilter)
  local filter = M.normalizeGlyphs(glyphFilter)
  if clockPoolCache[filter] ~= nil then return clockPoolCache[filter] end
  local out
  if filter == "letters" or filter == "all" then
    -- iconic Matrix halfwidth katakana: dense, uniform and same 0.5em advance
    out = splitUtf8(CLOCK_KANA)
  else
    out = splitUtf8(CLOCK_SYMBOLS)
  end
  clockPoolCache[filter] = out
  return out
end

-- Font choice: default Noto Sans Mono CJK JP has exact 0.5em halfwidth
-- glyphs (Latin, katakana, punctuation) and 1em CJK glyphs, so columns line
-- up. Russian and terminal use the monospace default (FiraCode) because
-- Noto's Cyrillic advances are proportional.
function M.fontFor(alphabet, viewFont)
  local f = type(viewFont) == "string" and viewFont ~= "" and viewFont or M.NOTO_FONT
  local a = M.normalizeAlphabet(alphabet)
  if (a == "russian" or a == "terminal") and f == M.NOTO_FONT then
    f = M.FIRA_FONT
  end
  return f
end

function M.cellEm(font)
  if font == M.NOTO_FONT then return M.EM_NOTO end
  return M.EM_FIRA
end

-- A cell string filling exactly cellW half-cells at the chosen font metrics.
function M.cellText(glyph, cellW)
  if cellW == 2 then
    if M.glyphCells(glyph) >= 2 then return glyph end
    return glyph .. " "
  end
  return glyph
end

function M.blankCell(cellW)
  if cellW == 2 then return "　" end -- U+3000, 1em wide
  return " "
end

function M.charGap(charW)
  return math.max(2, math.ceil((tonumber(charW) or 10) * 3))
end

-- deterministic integer hash / prng --------------------------------
local function hash(a, b, c, seed)
  local x = (a * 73856093 + b * 19349663 + c * 83492791 + (seed or 0) * 2654435761) % 2147483647
  x = (x * 1103515245 + 12345) % 2147483647
  return x
end

M.hash = hash

-- palette ----------------------------------------------------------
function M.palette(view, withAlpha)
  local alpha = type(withAlpha) == "function" and withAlpha or function(c) return c end
  local mode = M.normalizeColor(view and view.rain_color)
  if mode == "accent" then
    local base = type(view.accent) == "string" and view.accent ~= "" and view.accent or "primary"
    local body = alpha(base, 0.78)
    return {
      mode = "accent",
      levels = { base, body, alpha(base, 0.34) },
      bodyShades = { body },
      clock = base,
      streamHead = base,
      streamBody = body,
      colon = base,
      colonDim = alpha(base, 0.25),
      date = alpha(base, 0.60),
    }
  end
  -- Green palette from neo (st3w/neo): leading edge #aafff0, normal green
  -- #3aec8f, dark tail #146b3a; a few close green shades give uneven color
  -- per row without exploding the label count.
  local mint = "#aafff0"
  local green = "#3aec8f"
  local tail = "#146b3a"
  return {
    mode = "classic",
    levels = { mint, green, tail },
    bodyShades = { "#3aec8f", "#35dd87", "#40e98d", "#30d27e" },
    clock = mint,
    streamHead = mint,
    streamBody = green,
    colon = green,
    colonDim = alpha(green, 0.25),
    date = alpha(green, 0.55),
  }
end

function M.bodyColor(palette, row)
  local shades = palette.bodyShades or palette.levels
  local n = #shades
  if n <= 1 then return shades[1] or palette.levels[2] end
  local idx = (hash(row, 91, 0, 17) % n) + 1
  return shades[idx]
end

-- dist = 0 is the bright head, last cell (trail - 1) is the dark tail.
function M.rainColor(palette, dist, trail, row)
  if dist <= 0 then return palette.levels[1] end
  if dist >= trail - 1 then return palette.levels[3] end
  return M.bodyColor(palette, row)
end

-- Legacy numeric level colour: 0 = head, 1 = body, 2 = tail.
function M.levelColor(palette, level)
  local idx = clamp((tonumber(level) or 0) + 1, 1, #palette.levels)
  return palette.levels[idx]
end

-- rain field -------------------------------------------------------
-- Dense classic streams: every column (with density 1) has a long trail,
-- uniform neo-like speed 8 rows/s, small gap between streams.
-- opts: cols, rows, alphabet, glyphs, density, seed, pool, speed
function M.newState(cols, rows, opts)
  local o = opts or {}
  local ccount = math.max(1, math.floor(tonumber(cols) or tonumber(o.cols) or 20))
  local rcount = math.max(1, math.floor(tonumber(rows) or tonumber(o.rows) or 10))
  local seed = tonumber(o.seed) or M.DEFAULT_SEED
  local density = clamp(tonumber(o.density) or 1, 0.02, 1)
  local speed = tonumber(o.speed) or 8.0
  local alphabet = M.normalizeAlphabet(o.alphabet)
  local glyphs = M.normalizeGlyphs(o.glyphs)
  local pool = o.pool or M.pool(alphabet, glyphs)
  local columns = {}
  local maxTrail = math.max(4, math.min(24, math.floor(rcount * 0.9)))
  for col = 1, ccount do
    local active = (hash(col, 11, 0, seed) % 1000) < math.floor(density * 1000)
    local extra = (hash(col, 13, 0, seed) % 101) / 100
    local trail = math.floor(rcount * (0.35 + 0.33 * extra) + 0.5)
    trail = clamp(trail, 4, maxTrail)
    local gap = 1 + (hash(col, 14, 0, seed) % 4) -- 1..4 cells
    local cycle = rcount + trail + gap
    local phase = (hash(col, 15, 0, seed) % 1000) / 1000 * cycle
    columns[col] = {
      active = active,
      speed = speed,
      trail = trail,
      gap = gap,
      cycle = cycle,
      phase = phase,
    }
  end
  return {
    cols = ccount,
    rows = rcount,
    pool = pool,
    poolSize = #pool,
    seed = seed,
    columns = columns,
  }
end

-- Returns glyph, level (1 head, 2 body, 3 tail) or nil when empty.
function M.cellAt(state, col, row, t)
  local c = state.columns[col]
  if c == nil or not c.active then return nil, nil end
  local time = tonumber(t) or 0
  local pos = (c.phase + time * c.speed) % c.cycle
  local head = math.floor(pos - c.trail)
  local dist = head - row
  if dist < 0 or dist >= c.trail then return nil, nil end
  local tick = math.floor(time * 3)
  local idx = hash(col, row, tick, state.seed) % state.poolSize + 1
  local level = 2
  if dist == 0 then level = 1 elseif dist >= c.trail - 1 then level = 3 end
  return state.pool[idx], level
end

-- clock masks and date helpers --------------------------------------
local DIGITS = {
  ["0"] = {
    " ##### ", "##   ##", "##   ##", "##   ##", "##   ##",
    "##   ##", "##   ##", "##   ##", " ##### ",
  },
  ["1"] = {
    "  ##   ", " ###   ", "  ##   ", "  ##   ", "  ##   ",
    "  ##   ", "  ##   ", "  ##   ", "###### ",
  },
  ["2"] = {
    " ##### ", "##   ##", "     ##", "    ## ", "   ##  ",
    "  ##   ", " ##    ", "##     ", "#######",
  },
  ["3"] = {
    " ##### ", "##   ##", "     ##", "    ## ", "   ### ",
    "     ##", "     ##", "##   ##", " ##### ",
  },
  ["4"] = {
    "   ### ", "  #### ", " ## ## ", "##  ## ", "#######",
    "    ## ", "    ## ", "    ## ", "    ## ",
  },
  ["5"] = {
    "#######", "##     ", "##     ", "###### ", "     ##",
    "     ##", "     ##", "##   ##", " ##### ",
  },
  ["6"] = {
    " ##### ", "##     ", "##     ", "###### ", "##   ##",
    "##   ##", "##   ##", "##   ##", " ##### ",
  },
  ["7"] = {
    "#######", "##   ##", "     ##", "    ## ", "    ## ",
    "   ##  ", "   ##  ", "   ##  ", "   ##  ",
  },
  ["8"] = {
    " ##### ", "##   ##", "##   ##", " ##### ", "##   ##",
    "##   ##", "##   ##", "##   ##", " ##### ",
  },
  ["9"] = {
    " ##### ", "##   ##", "##   ##", "#######", "     ##",
    "     ##", "     ##", "     ##", " ##### ",
  },
}
local COLON = { " ", " ", "#", "#", " ", " ", "#", "#", " " }

-- Slot start char columns (1-based) inside the 37-char clock rows.
M.CLOCK_SLOTS = {
  { char = 1, col = 1 },
  { char = 2, col = 10 },
  { char = 4, col = 22 },
  { char = 5, col = 31 },
}
M.COLON_COL = 19

-- Returns 9 rows of 37 boolean cells (true = part of the digit/colon).
function M.clockMask(text)
  local s = tostring(text or "")
  local out = {}
  for r = 1, M.CLOCK_ROWS do
    local row = {}
    for i = 1, M.CLOCK_COLS do row[i] = false end
    for _, slot in ipairs(M.CLOCK_SLOTS) do
      local ch = s:sub(slot.char, slot.char)
      local pat = DIGITS[ch] or DIGITS["0"]
      for x = 1, 7 do
        row[slot.col + x - 1] = pat[r]:sub(x, x) == "#"
      end
    end
    row[M.COLON_COL] = COLON[r] == "#"
    out[r] = row
  end
  return out
end

function M.isoWeeksInYear(year)
  local ok, jan1 = pcall(os.date, "*t", os.time({ year = year, month = 1, day = 1, hour = 12 }))
  if not ok or type(jan1) ~= "table" then return 52 end
  local w = tonumber(jan1.wday) or 2
  local leap = (year % 4 == 0 and year % 100 ~= 0) or (year % 400 == 0)
  if w == 5 or (w == 4 and leap) then return 53 end
  return 52
end

function M.isoWeek(t)
  local year = tonumber(t and t.year) or 1970
  local yday = tonumber(t and t.yday) or 1
  local wday = tonumber(t and t.wday) or 2
  local dow = (wday + 5) % 7
  local week = math.floor((yday - dow + 9) / 7)
  if week < 1 then return M.isoWeeksInYear(year - 1) end
  if week > M.isoWeeksInYear(year) then return 1 end
  return week
end

-- layouts -----------------------------------------------------------
-- screen: grid with optional footer for the date under the clock.
-- em = advance of a halfwidth cell as a fraction of fontSize (0.5 for Noto).
function M.screenLayout(width, height, cellW, em, footerPx)
  local W = math.max(640, math.floor(tonumber(width) or 1920))
  local H = math.max(480, math.floor(tonumber(height) or 1080))
  local cw = cellW == 2 and 2 or 1
  local emv = tonumber(em) or M.EM_NOTO
  local cellPx = clamp(math.floor(H * 0.030), 14, 32)
  local padX = clamp(math.floor(W * 0.025), 16, 64)
  local padY = clamp(math.floor(H * 0.025), 12, 56)
  local charW = cellPx * emv
  local slotPx = charW * cw
  local cols = math.max(20, math.floor((W - 2 * padX) / slotPx))
  local lineFactor = (emv == M.EM_NOTO) and M.LINE_NOTO or M.LINE_FIRA
  local linePx = math.max(1, math.floor(cellPx * lineFactor))
  local footer = math.max(0, math.floor(tonumber(footerPx) or 0))
  local rows = math.max(12, math.floor((H - 2 * padY - footer) / linePx))
  return {
    cellPx = cellPx,
    padX = padX,
    padY = padY,
    charW = charW,
    slotPx = slotPx,
    cols = cols,
    rows = rows,
    cellW = cw,
    cellEm = emv,
    linePx = linePx,
    footerPx = footer,
    contentW = cols * slotPx,
  }
end

-- card: rain block inside mono.card (contentW = width - 28)
function M.cardLayout(width, cellW, em)
  local w = math.max(120, math.floor(tonumber(width) or 320))
  local cw = cellW == 2 and 2 or 1
  local emv = tonumber(em) or M.EM_NOTO
  local contentW = w - 28
  local rainPx = clamp(math.floor(w / 26), 10, 18)
  local charW = rainPx * emv
  local slotPx = charW * cw
  local cols = math.max(8, math.floor(contentW / slotPx))
  local ratio = cw == 2 and 0.65 or 0.30
  local rows = clamp(math.floor(cols * ratio), 6, 24)
  return {
    rainPx = rainPx,
    charW = charW,
    slotPx = slotPx,
    cols = cols,
    rows = rows,
    cellW = cw,
    cellEm = emv,
    contentW = contentW,
  }
end

return M
