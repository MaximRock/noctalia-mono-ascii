--!nonstrict
-- maximrock/rain model: alphabets, palettes, deterministic rain field,
-- 7x9 clock masks and layout helpers. Pure functions (no UI, no noctalia).

local M = {}

M.CHAR_EM = 0.64
M.CLOCK_ROWS = 9
M.CLOCK_COLS = 37
M.DEFAULT_SEED = 20261230
M.LEVELS = 3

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

local function merge(list)
  local out = {}
  for _, chars in ipairs(list) do
    for _, ch in ipairs(chars) do out[#out + 1] = ch end
  end
  return out
end

local PUNCT = "0123456789:;.!?+-=*/<>[]{}()#$%&@^~_"
local TERMINAL_SYMBOLS = "0123456789$#%&@*+-=/\\|<>[]{}();:!?^~_░▒▓│─┌┐└┘├┤┬┴┼"

local RAW = {
  classic = {
    width = 1,
    letters = "ｦｧｨｩｪｫｬｭｮｯｰｱｲｳｴｵｶｷｸｹｺｻｼｽｾｿﾀﾁﾂﾃﾄﾅﾆﾇﾈﾉﾊﾋﾌﾍﾎﾏﾐﾑﾒﾓﾔﾕﾖﾗﾘﾙﾚﾛﾜﾝABCDEFGHIJKLMNOPQRSTUVWXYZ",
    symbols = PUNCT,
  },
  japanese = {
    width = 2,
    letters = "あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわをんアイウエオカキクケコサシスセソタチツテトナニヌネノハヒフヘホマミムメモヤユヨラリルレロワン",
    symbols = "0123456789・。、「」『』",
  },
  chinese = {
    width = 2,
    letters = "天地玄黄宇宙洪荒日月盈昃辰宿列张寒来暑往秋收冬藏闰余成岁律吕调阳云腾致雨露结为霜金生丽水玉出昆冈剑号巨阙珠称夜光果珍李柰菜重芥姜海咸河淡鳞潜羽翔龙师火帝鸟官人皇始制文字乃服衣裳",
    symbols = "0123456789。，、；：？！《》「」【】",
  },
  latin = {
    width = 1,
    letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ",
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
    return {
      mode = "accent",
      levels = {
        base,
        alpha(base, 0.72),
        alpha(base, 0.34),
      },
      clock = base,
      colon = base,
      colonDim = alpha(base, 0.25),
      date = alpha(base, 0.60),
    }
  end
  local body = "#39ff14"
  return {
    mode = "classic",
    levels = {
      "#d8ffe0",
      body,
      alpha(body, 0.38),
    },
    clock = "#d8ffe0",
    colon = body,
    colonDim = alpha(body, 0.25),
    date = alpha(body, 0.55),
  }
end

function M.levelColor(palette, dist)
  local idx = clamp((tonumber(dist) or 0) + 1, 1, #palette.levels)
  return palette.levels[idx]
end

-- rain field -------------------------------------------------------
-- opts: cols, rows, alphabet, glyphs, density, seed, pool
function M.newState(cols, rows, opts)
  local o = opts or {}
  local ccount = math.max(1, math.floor(tonumber(cols) or tonumber(o.cols) or 20))
  local rcount = math.max(1, math.floor(tonumber(rows) or tonumber(o.rows) or 10))
  local seed = tonumber(o.seed) or M.DEFAULT_SEED
  local density = clamp(tonumber(o.density) or 0.35, 0.02, 1)
  local alphabet = M.normalizeAlphabet(o.alphabet)
  local glyphs = M.normalizeGlyphs(o.glyphs)
  local pool = o.pool or M.pool(alphabet, glyphs)
  local columns = {}
  for col = 1, ccount do
    local active = (hash(col, 11, 0, seed) % 1000) < math.floor(density * 1000)
    local speed = 3.5 + (hash(col, 12, 0, seed) % 46) / 10 -- 3.5..8.0 rows/s
    local trail = 7 + (hash(col, 13, 0, seed) % 7) -- 7..13 cells
    local gap = 3 + (hash(col, 14, 0, seed) % 6) -- 3..8 cells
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

-- Returns glyph, level (1..LEVELS) or nil when the cell is empty.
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
  local level = math.min(dist + 1, M.LEVELS)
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

function M.clockMask(text)
  local s = tostring(text or "")
  local out = {}
  for r = 1, M.CLOCK_ROWS do
    local row = {}
    for i = 1, M.CLOCK_COLS do row[i] = " " end
    for slotIndex, slot in ipairs(M.CLOCK_SLOTS) do
      local ch = s:sub(slot.char, slot.char)
      local pat = DIGITS[ch] or DIGITS["0"]
      for x = 1, 7 do
        local c = pat[r]:sub(x, x)
        row[slot.col + x - 1] = (c == "#") and "█" or " "
      end
    end
    row[M.COLON_COL] = (COLON[r] == "#") and "█" or " "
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
-- screen: text grid; returns pixel sizes + grid columns/rows
function M.screenLayout(width, height, cellW)
  local W = math.max(640, math.floor(tonumber(width) or 1920))
  local H = math.max(480, math.floor(tonumber(height) or 1080))
  local cw = cellW == 2 and 2 or 1
  local cellPx = clamp(math.floor(H * 0.024), 14, 28)
  local padX = clamp(math.floor(W * 0.025), 16, 64)
  local padY = clamp(math.floor(H * 0.025), 12, 56)
  local charW = cellPx * M.CHAR_EM
  local slotPx = charW * cw
  local cols = math.max(20, math.floor((W - 2 * padX) / slotPx))
  local linePx = math.max(1, math.floor(cellPx * 1.26))
  local rows = math.max(12, math.floor((H - 2 * padY) / linePx))
  return {
    cellPx = cellPx,
    padX = padX,
    padY = padY,
    charW = charW,
    slotPx = slotPx,
    cols = cols,
    rows = rows,
    totalChars = cols * cw,
    cellW = cw,
    contentW = cols * slotPx,
  }
end

-- card: rain block inside mono.card (contentW = width - 28)
function M.cardLayout(width, cellW)
  local w = math.max(120, math.floor(tonumber(width) or 320))
  local cw = cellW == 2 and 2 or 1
  local contentW = w - 28
  local rainPx = clamp(math.floor(w / 26), 10, 18)
  local charW = rainPx * M.CHAR_EM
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
    totalChars = cols * cw,
    cellW = cw,
    contentW = contentW,
  }
end

return M
