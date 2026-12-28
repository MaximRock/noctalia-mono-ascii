--!nonstrict
-- usage: TUI-карточка в стиле mono-ascii — TIME // DAY (часы-«линейка дня»):
-- крупное время, 24 клетки суток (1 клетка = 1 час), 30 клеток текущего часа
-- (1 клетка = 2 минуты), дата и остаток до полуночи.
-- Двоеточие мигает раз в секунду при animate = true.
-- Настройки — из lib/config.luau (копия shared/config.luau) (секция clock + appearance).

local mono = require("./lib/mono_ascii.luau")
local view = mono.widget("clock")
local CONTENT_W = view.width - 28

local DAY_CELLS = 24
local HOUR_CELLS = 30
local TIME_FONT_SIZE = 30
local BAR_FONT_SIZE = 11
local FOOTER_FONT_SIZE = 10

local function label(props)
  props.fontFamily = props.fontFamily or view.font
  return ui.label(props)
end

local function clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

local function nowParts()
  local ok, t = pcall(os.date, "*t")
  if ok and type(t) == "table" then return t end
  return { year = 1970, month = 1, day = 1, hour = 0, min = 0, sec = 0, wday = 2, yday = 1 }
end

local function timeParts(t)
  local h = clamp(math.floor(tonumber(t.hour) or 0), 0, 23)
  local m = clamp(math.floor(tonumber(t.min) or 0), 0, 59)
  local s = clamp(math.floor(tonumber(t.sec) or 0), 0, 59)
  return h, m, s
end

local function weekdayLabel(wday)
  local d = tonumber(wday) or 2
  if d == 1 then return mono.tr("wd_sun") end
  if d == 2 then return mono.tr("wd_mon") end
  if d == 3 then return mono.tr("wd_tue") end
  if d == 4 then return mono.tr("wd_wed") end
  if d == 5 then return mono.tr("wd_thu") end
  if d == 6 then return mono.tr("wd_fri") end
  return mono.tr("wd_sat")
end

local function timeRow(t)
  local h, m, s = timeParts(t)
  local use24 = view.use_24h ~= false
  local hh
  local suffix = nil
  if use24 then
    hh = string.format("%02d", h)
  else
    local h12 = h % 12
    if h12 == 0 then h12 = 12 end
    hh = string.format("%02d", h12)
    suffix = h < 12 and "AM" or "PM"
  end
  local mm = string.format("%02d", m)
  local ss = string.format("%02d", s)

  local colonColor = view.accent
  if view.animate ~= false and (s % 2 == 1) then
    colonColor = mono.withAlpha(view.accent, 0.25)
  end

  local children = {}
  local function add(text, fontSize, color, weight)
    children[#children + 1] = label({
      text = text,
      fontSize = fontSize,
      fontWeight = weight,
      color = color,
    })
  end

  add(hh, TIME_FONT_SIZE, "on_surface", "bold")
  add(":", TIME_FONT_SIZE, colonColor, "bold")
  add(mm, TIME_FONT_SIZE, "on_surface", "bold")
  if view.show_seconds == true then
    add(":", TIME_FONT_SIZE, colonColor, "bold")
    add(ss, TIME_FONT_SIZE, "on_surface", "bold")
  end
  if suffix ~= nil then
    add(" " .. suffix, 12, "on_surface_variant", "bold")
  end

  return ui.row({ width = CONTENT_W, gap = 0, align = "end" }, children)
end

local function barRow(caption, totalCells, past, fill, empty, sec)
  local animated = view.animate ~= false
  local markerColor = view.accent
  if animated and (sec % 2 == 1) then
    markerColor = mono.withAlpha(view.accent, 0.55)
  end
  local waveColor = mono.withAlpha(view.accent, 0.45)
  local waveIndex = nil
  if animated and past > 0 then
    waveIndex = (sec % past) + 1
  end

  local cells = {}
  local function addCell(ch, color)
    local last = cells[#cells]
    if last ~= nil and last.color == color then
      last.text = last.text .. ch
    else
      cells[#cells + 1] = { text = ch, color = color }
    end
  end

  for i = 1, totalCells do
    if i <= past then
      addCell(fill, i == waveIndex and waveColor or "on_surface")
    elseif i == past + 1 then
      addCell(fill, markerColor)
    else
      addCell(empty, "on_surface_variant/0.3")
    end
  end

  local runs = {}
  for _, cell in ipairs(cells) do
    runs[#runs + 1] = label({ text = cell.text, fontSize = BAR_FONT_SIZE, color = cell.color })
  end

  return ui.row({ width = CONTENT_W, gap = 6, align = "center" }, {
    label({
      text = caption,
      fontSize = 10,
      fontWeight = "bold",
      color = "on_surface_variant",
    }),
    ui.row({ gap = 0, align = "center" }, runs),
  })
end

local function footerText(t)
  local h, m, s = timeParts(t)
  local remain = 86400 - (h * 3600 + m * 60 + s)
  if remain < 0 then remain = 0 end
  local rh = math.floor(remain / 3600)
  local rm = math.floor((remain % 3600) / 60)
  local left = string.format("%02d:%02d %s", rh, rm, mono.tr("left_word"))
  if view.show_date == false then return left end
  local date = string.format(
    "%02d.%02d.%04d",
    tonumber(t.day) or 1,
    tonumber(t.month) or 1,
    tonumber(t.year) or 1970
  )
  return date .. " · " .. left
end

local function render()
  local t = nowParts()
  local h, m, s = timeParts(t)

  local glyphs = type(view.glyphs) == "table" and view.glyphs or {}
  local fill = type(glyphs.fill) == "string" and glyphs.fill ~= "" and glyphs.fill or "█"
  local empty = type(glyphs.empty) == "string" and glyphs.empty ~= "" and glyphs.empty or "░"

  desktopWidget.render(mono.card(view, {
    mono.header(view, mono.tr("title"), weekdayLabel(t.wday)),
    timeRow(t),
    barRow(mono.tr("day_word"), DAY_CELLS, h, fill, empty, s),
    barRow(mono.tr("hour_word"), HOUR_CELLS, math.floor(m / 2), fill, empty, s),
    label({
      text = mono.format.fit(footerText(t), 38),
      fontSize = FOOTER_FONT_SIZE,
      color = "on_surface_variant",
    }),
  }))
end

function onCardClick()
  -- First version: the card is informational; no click action.
end

function update()
  if type(desktopWidget.setWantsSecondTicks) == "function" then
    desktopWidget.setWantsSecondTicks(true)
  else
    noctalia.setUpdateInterval(1000)
  end
  render()
end

update()
