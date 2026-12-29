--!nonstrict
-- maximrock/saver model: pure functions for the night board (no UI, no noctalia).
-- Used by render.luau (screen + card) and by the offline Lua harness.

local M = {}

M.DAY_CELLS = 72
M.HOUR_CELLS = 60
M.DIGIT_ROWS = 7
-- Actual advance of FiraCode Nerd Font Mono glyphs as rendered by Noctalia
-- (measured from live card/board screenshots; bold block and regular cells alike).
M.CHAR_EM = 0.64

local DIGITS = {
  ["0"] = { "█████", "█   █", "█   █", "█   █", "█   █", "█   █", "█████" },
  ["1"] = { "  █  ", " ██  ", "  █  ", "  █  ", "  █  ", "  █  ", "█████" },
  ["2"] = { "█████", "    █", "    █", "█████", "█    ", "█    ", "█████" },
  ["3"] = { "█████", "    █", "    █", "█████", "    █", "    █", "█████" },
  ["4"] = { "█   █", "█   █", "█   █", "█████", "    █", "    █", "    █" },
  ["5"] = { "█████", "█    ", "█    ", "█████", "    █", "    █", "█████" },
  ["6"] = { "█████", "█    ", "█    ", "█████", "█   █", "█   █", "█████" },
  ["7"] = { "█████", "    █", "   █ ", "  █  ", "  █  ", "  █  ", "  █  " },
  ["8"] = { "█████", "█   █", "█   █", "█████", "█   █", "█   █", "█████" },
  ["9"] = { "█████", "█   █", "█   █", "█████", "    █", "    █", "█████" },
}

local COLON_ROWS = { [2] = true, [3] = true, [5] = true, [6] = true }

local function clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

function M.clamp(v, lo, hi)
  return clamp(v, lo, hi)
end

function M.timeParts(t)
  local tt = type(t) == "table" and t or {}
  local h = math.floor(tonumber(tt.hour) or 0) % 24
  local m = math.floor(tonumber(tt.min) or 0) % 60
  local s = math.floor(tonumber(tt.sec) or 0) % 60
  return h, m, s
end

-- 7 rows of 5x7 block digits HH:MM; left/right are 11 chars (digit, space, digit),
-- colon is 1 char. Render adds one space around the colon column.
function M.clockRows(hour, minute)
  local h = math.floor(tonumber(hour) or 0) % 24
  local m = math.floor(tonumber(minute) or 0) % 60
  local hh = string.format("%02d", h)
  local mm = string.format("%02d", m)
  local h1 = DIGITS[hh:sub(1, 1)]
  local h2 = DIGITS[hh:sub(2, 2)]
  local m1 = DIGITS[mm:sub(1, 1)]
  local m2 = DIGITS[mm:sub(2, 2)]
  local rows = {}
  for r = 1, M.DIGIT_ROWS do
    rows[r] = {
      left = h1[r] .. " " .. h2[r],
      right = m1[r] .. " " .. m2[r],
      colon = COLON_ROWS[r] and "█" or " ",
    }
  end
  return rows
end

function M.utf8Len(s)
  local str = tostring(s or "")
  local i, n, len = 1, 0, #str
  while i <= len do
    local b = string.byte(str, i) or 0
    if b < 0x80 then i = i + 1
    elseif b < 0xE0 then i = i + 2
    elseif b < 0xF0 then i = i + 3
    else i = i + 4 end
    n = n + 1
  end
  return n
end

function M.isoWeeksInYear(year)
  local ok, jan1 = pcall(os.date, "*t", os.time({ year = year, month = 1, day = 1, hour = 12 }))
  if not ok or type(jan1) ~= "table" then return 52 end
  local w = tonumber(jan1.wday) or 2
  local leap = (year % 4 == 0 and year % 100 ~= 0) or (year % 400 == 0)
  if w == 5 or (w == 4 and leap) then return 53 end
  return 52
end

-- ISO-8601 week number from os.date("*t") fields.
function M.isoWeek(t)
  local year = tonumber(t and t.year) or 1970
  local yday = tonumber(t and t.yday) or 1
  local wday = tonumber(t and t.wday) or 2
  local dow = (wday + 5) % 7 -- Monday=0 .. Sunday=6
  local week = math.floor((yday - dow + 9) / 7)
  if week < 1 then return M.isoWeeksInYear(year - 1) end
  if week > M.isoWeeksInYear(year) then return 1 end
  return week
end

-- 72 DAY cells: 20 minutes each.
function M.dayPast(hour, minute)
  local minutes = (math.floor(tonumber(hour) or 0) % 24) * 60 + (math.floor(tonumber(minute) or 0) % 60)
  local past = math.floor(minutes / 20)
  if past < 0 then past = 0 end
  if past > M.DAY_CELLS then past = M.DAY_CELLS end
  return past
end

-- 60 HOUR cells: 1 minute each.
function M.hourPast(minute)
  local m = math.floor(tonumber(minute) or 0) % 60
  local past = math.floor(m)
  if past < 0 then past = 0 end
  if past > M.HOUR_CELLS then past = M.HOUR_CELLS end
  return past
end

-- Cell tones: past | wave (3-cell fading tail) | marker | future.
function M.barCells(total, past, sec, animate)
  local cells = {}
  local p = clamp(math.floor(tonumber(past) or 0), 0, total)
  local s = math.floor(tonumber(sec) or 0)
  local animated = animate ~= false
  local head = nil
  if animated and p > 0 then head = (s % p) + 1 end
  for i = 1, total do
    if i <= p then
      local alpha = nil
      if head ~= nil then
        local dist = (head - i) % p
        if dist == 0 then alpha = 0.55
        elseif dist == 1 then alpha = 0.30
        elseif dist == 2 then alpha = 0.12 end
      end
      if alpha ~= nil then
        cells[i] = { ch = "█", tone = "wave", alpha = alpha }
      else
        cells[i] = { ch = "█", tone = "past" }
      end
    elseif i == p + 1 then
      local alpha = nil
      if animated and (s % 2 == 1) then alpha = 0.55 end
      cells[i] = { ch = "█", tone = "marker", alpha = alpha }
    else
      cells[i] = { ch = "░", tone = "future" }
    end
  end
  return cells
end

function M.colonAlpha(sec, animate)
  if animate == false then return nil end
  if math.floor(tonumber(sec) or 0) % 2 == 1 then return 0.25 end
  return nil
end

function M.midnightRemain(hour, minute, sec)
  local remain = 86400 - ((tonumber(hour) or 0) * 3600 + (tonumber(minute) or 0) * 60 + (tonumber(sec) or 0))
  if remain < 0 then remain = 0 end
  if remain > 86400 then remain = 86400 end
  return remain
end

function M.fmtUptime(seconds)
  local s = math.max(0, math.floor(tonumber(seconds) or 0))
  local d = math.floor(s / 86400); s = s % 86400
  local h = math.floor(s / 3600); s = s % 3600
  local m = math.floor(s / 60)
  if d > 0 then return string.format("%dd %02dh", d, h) end
  if h > 0 then return string.format("%dh %02dm", h, m) end
  return string.format("%dm", m)
end

function M.fmtRate(bps)
  local v = math.max(0, tonumber(bps) or 0)
  if v >= 1024 * 1024 then return string.format("%.1fM/s", v / (1024 * 1024)) end
  if v >= 1024 then return string.format("%.1fK/s", v / 1024) end
  return string.format("%dB/s", math.floor(v + 0.5))
end

function M.parseGeneration(text)
  local s = tostring(text or "")
  local gen = s:match("system%-(%d+)%-link")
  if gen == nil then gen = s:match("^%s*(%d+)%s*$") end
  if gen == nil then return nil end
  return tonumber(gen)
end

-- Tick labels "00 03 06 ... 21" under the 72-cell DAY bar (same char grid).
function M.dayTicks(total)
  local width = math.max(0, math.floor(tonumber(total) or M.DAY_CELLS))
  local buf = {}
  for i = 1, width do buf[i] = " " end
  for h = 0, 21, 3 do
    local pos = h * 3
    local s = string.format("%02d", h)
    for i = 1, #s do
      local idx = pos + i
      if idx <= width then buf[idx] = s:sub(i, i) end
    end
  end
  return table.concat(buf)
end

-- Desktop card sizes derived from width. 25 clock chars (26 px at width 560)
-- and the DAY row (5 caption chars + 6 px gap + 72 cells) must both fit into
-- contentW with real glyph advance M.CHAR_EM.
function M.cardSizes(width)
  local w = math.max(320, math.floor(tonumber(width) or 560))
  local contentW = w - 28
  local digitPx = clamp(math.floor(contentW / 20), 20, 30)
  local barPx = clamp(math.floor((contentW - 6) / ((5 + M.DAY_CELLS) * M.CHAR_EM)), 7, 12)
  local footerPx = clamp(math.floor(contentW / 52), 8, 11)
  return {
    contentW = contentW,
    digitPx = digitPx,
    barPx = barPx,
    footerPx = footerPx,
    -- Keep the card's outer height close to the previous 560x462 size even
    -- with smaller 26 px clock digits: distribute the freed height between rows.
    cardGap = clamp(math.floor(w * 0.045), 12, 28),
  }
end

-- Fullscreen sizes derived from output width/height.
function M.screenSizes(width, height)
  local w = math.max(640, math.floor(tonumber(width) or 1920))
  local h = math.max(480, math.floor(tonumber(height) or 1080))
  local digitByH = math.floor(h * 0.044)
  local digitByW = math.floor((w * 0.8) / (25 * M.CHAR_EM))
  local digitPx = clamp(math.min(digitByH, digitByW), 24, 80)
  local barByH = math.floor(h * 0.013)
  local barByW = math.floor((w * 0.78 - 8) / ((5 + M.DAY_CELLS) * M.CHAR_EM))
  local barPx = clamp(math.min(barByH, barByW), 10, 24)
  local headerPx = clamp(math.floor(h * 0.015), 12, 22)
  local footerPx = clamp(math.floor(h * 0.014), 11, 20)
  local hintPx = clamp(math.floor(h * 0.013), 10, 18)
  local padH = clamp(math.floor(w * 0.035), 24, 96)
  local padV = clamp(math.floor(h * 0.04), 20, 80)
  return {
    contentW = w - 2 * padH,
    digitPx = digitPx,
    barPx = barPx,
    headerPx = headerPx,
    footerPx = footerPx,
    hintPx = hintPx,
    padH = padH,
    padV = padV,
    sectionGap = clamp(math.floor(h * 0.014), 8, 24),
    blockGap = clamp(math.floor(h * 0.01), 6, 16),
    lineGap = clamp(math.floor(h * 0.006), 4, 10),
  }
end

function M.footerFits(left, right, px, contentW)
  local size = math.max(1, tonumber(px) or 10)
  local maxChars = math.floor((tonumber(contentW) or 0) / (size * M.CHAR_EM))
  local n = M.utf8Len(left) + M.utf8Len(right) + 2
  return n <= maxChars
end

return M
