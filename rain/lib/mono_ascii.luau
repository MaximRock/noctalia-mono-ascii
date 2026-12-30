--!nonstrict
-- Общая библиотека рендера TUI-карточек в стиле mono-ascii
-- для виджетов Noctalia maximrock/{disk,ram,cpu,gpu,system,net,nixos,github,clock}.
-- Читает единый конфиг: require("./config.luau") из той же папки.
-- При наличии `noctalia.getConfig` накладывает пользовательские настройки поверх дефолтов.
-- Требует плагин API 22 (require); Noctalia v5.6.0 поддерживает до API 56.
local config = require("./config.luau")

local DEFAULT_FONT = "FiraCode Nerd Font Mono"
local PAD = 14
local BORDER_W = 2 * PAD -- 28

local GLYPH_BANKS = type(config.glyph_banks) == "table" and config.glyph_banks or {
  blocks = { fill = "█", empty = "░" },
  chars  = { fill = "#", empty = "·" },
  dots   = { fill = "●", empty = "·" },
}

local M = {}

-- утилиты --------------------------------------------------------------
local function clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

local function toInt(v, def)
  if type(v) ~= "number" then return def end
  return math.floor(v + 0.5)
end

-- акцент --------------------------------------------------------------
local function normalizeAccent(value)
  if value == "primary" then return value end
  if type(value) == "string" then
    if #value == 7 and value:match("^#%x%x%x%x%x%x$") then return value end
    if #value == 9 and value:match("^#%x%x%x%x%x%x%x%x$") then return value end
  end
  return "primary"
end

local function fillFor(transparency)
  local t = clamp(toInt(transparency, 30), 0, 100)
  local alphaByte = math.floor((100 - t) * 255 / 100 + 0.5)
  return string.format("#000000%02x", alphaByte)
end

-- глифы ---------------------------------------------------------------
local function resolveGlyphs(glyphs)
  if type(glyphs) == "string" then
    local bank = GLYPH_BANKS[glyphs]
    if bank then return bank end
    return GLYPH_BANKS.blocks
  end
  if type(glyphs) == "table" and type(glyphs.fill) == "string" and type(glyphs.empty) == "string" then
    return glyphs
  end
  return GLYPH_BANKS.blocks
end

-- допустимые значения выравнивания (пустая строка = не задано)
local JUSTIFY_VALUES = {
  start = true, center = true, ["end"] = true,
  space_between = true, space_around = true, space_evenly = true,
}

local function normalizeJustify(value)
  if type(value) == "string" and JUSTIFY_VALUES[value] then return value end
  return nil
end

-- допустимые значения select-настроек
local CORES_VALUES = { sparkline = true, bars = true, off = true }
local TREE_STYLES = { classic = true, cyber = true, blizzard = true }
local SNOWMAN_STYLES = { chill = true, waving = true, blizzard = true }
local ROW_VALUES = { cpu = true, ram = true, disk = true, gpu = true, swap = true }

-- Ключи настроек, объявленные в plugin.toml каждого плагина.
-- noctalia.getConfig(key) резолвит только объявленные ключи (иначе пишет
-- предупреждение в лог), поэтому читаем ровно ключи текущего виджета:
-- общие appearance-ключи + ключи его секции в config.luau.
local PLUGIN_APPEARANCE_KEYS = {
  "font", "accent", "transparency", "bar", "glyphs",
  "width", "radius", "segments", "ascii_cells", "min_height", "justify",
}
local ANIM_APPEARANCE_KEYS = {
  "font", "accent", "transparency",
  "width", "radius", "min_height", "justify",
}
-- плагины с уменьшенным набором appearance-ключей (без полос/glyphs)
local COMPACT_APPEARANCE_PLUGINS = { anim = true, github = true, clock = true, saver = true, rain = true }

local function readUserConfig(name, section)
  if type(noctalia) ~= "table" or type(noctalia.getConfig) ~= "function" then
    return nil
  end
  local keys = {}
  local seen = {}
  local appKeys = COMPACT_APPEARANCE_PLUGINS[name] and ANIM_APPEARANCE_KEYS or PLUGIN_APPEARANCE_KEYS
  for _, k in ipairs(appKeys) do
    keys[#keys + 1] = k
    seen[k] = true
  end
  for k in pairs(section) do
    if type(k) == "string" and not seen[k] then
      keys[#keys + 1] = k
      seen[k] = true
    end
  end
  local user = {}
  local any = false
  for _, k in ipairs(keys) do
    local ok, value = pcall(noctalia.getConfig, k)
    if ok and value ~= nil then
      user[k] = value
      any = true
    end
  end
  return any and user or nil
end

-- наложение пользовательского конфига (noctalia.getConfig) -------------
local function applyUserConfig(style, user)
  if not user then return style end
  local handled = {}

  if user.font ~= nil then
    handled.font = true
    if type(user.font) == "string" and user.font ~= "" then style.font = user.font end
  end
  if user.accent ~= nil then
    handled.accent = true
    style.accent = normalizeAccent(user.accent)
  end
  if user.transparency ~= nil then
    handled.transparency = true
    style.transparency = clamp(toInt(user.transparency, style.transparency), 0, 100)
    style.fill = fillFor(style.transparency)
  end
  if user.bar ~= nil then
    handled.bar = true
    if user.bar == "ascii" or user.bar == "segments" then style.bar = user.bar end
  end
  if user.glyphs ~= nil then
    handled.glyphs = true
    if type(user.glyphs) == "string" or type(user.glyphs) == "table" then
      style.glyphs = resolveGlyphs(user.glyphs)
    end
  end
  if user.width ~= nil then
    handled.width = true
    style.width = clamp(toInt(user.width, style.width), 120, 2000)
  end
  if user.radius ~= nil then
    handled.radius = true
    style.radius = clamp(toInt(user.radius, style.radius), 0, 128)
  end
  if user.segments ~= nil then
    handled.segments = true
    style.segments = clamp(toInt(user.segments, style.segments), 4, 64)
  end
  if user.ascii_cells ~= nil then
    handled.ascii_cells = true
    style.ascii_cells = clamp(toInt(user.ascii_cells, style.ascii_cells), 8, 64)
  end
  if user.min_height ~= nil then
    handled.min_height = true
    style.min_height = clamp(toInt(user.min_height, style.min_height), 0, 4000)
  end
  if user.justify ~= nil then
    handled.justify = true
    style.justify = normalizeJustify(user.justify)
  end
  if user.update_ms ~= nil then
    handled.update_ms = true
    style.update_ms = clamp(toInt(user.update_ms, style.update_ms), 500, 300000)
  end
  if user.timeout_min ~= nil then
    handled.timeout_min = true
    style.timeout_min = clamp(toInt(user.timeout_min, style.timeout_min or 10), 0, 240)
  end
  if user.store_refresh_ms ~= nil then
    handled.store_refresh_ms = true
    style.store_refresh_ms = clamp(toInt(user.store_refresh_ms, style.store_refresh_ms or 300000), 10000, 3600000)
  end
  if user.graph_weeks ~= nil then
    handled.graph_weeks = true
    style.graph_weeks = clamp(toInt(user.graph_weeks, style.graph_weeks or 16), 8, 26)
  end
  if user.fps ~= nil then
    handled.fps = true
    style.fps = clamp(toInt(user.fps, style.fps or 12), 1, 30)
  end

  local boolKeys = {
    "animate", "snow", "show_header", "show_temp", "show_freq", "show_load",
    "show_vram", "show_swap", "show_uptime", "show_net",
    "show_version", "show_kernel", "show_closure", "show_fs",
    "show_graph", "show_events", "show_profile",
    "show_date", "show_seconds", "use_24h", "show_stats", "show_clock", "show_header",
  }
  for _, k in ipairs(boolKeys) do
    if user[k] ~= nil then
      handled[k] = true
      if type(user[k]) == "boolean" then style[k] = user[k] end
    end
  end

  local stringKeys = { "model", "path", "disk_path", "interface", "username" }
  for _, k in ipairs(stringKeys) do
    if user[k] ~= nil then
      handled[k] = true
      if type(user[k]) == "string" then style[k] = user[k] end
    end
  end

  if user.cores ~= nil then
    handled.cores = true
    if type(user.cores) == "string" and CORES_VALUES[user.cores] then style.cores = user.cores end
  end
  if user.tree_style ~= nil then
    handled.tree_style = true
    if type(user.tree_style) == "string" and TREE_STYLES[user.tree_style] then
      style.tree_style = user.tree_style
    end
  end
  if user.snowman_style ~= nil then
    handled.snowman_style = true
    if type(user.snowman_style) == "string" and SNOWMAN_STYLES[user.snowman_style] then
      style.snowman_style = user.snowman_style
    end
  end
  if user.rows ~= nil then
    handled.rows = true
    if type(user.rows) == "table" then
      local rows = {}
      for _, row in ipairs(user.rows) do
        if type(row) == "string" and ROW_VALUES[row] then rows[#rows + 1] = row end
      end
      if #rows > 0 then style.rows = rows end
    end
  end

  -- любые будущие ключи секции пробрасываем как есть
  for k, v in pairs(user) do
    if not handled[k] and v ~= nil then
      style[k] = v
    end
  end
  return style
end

-- стиль виджета: appearance + переопределения секции + user config -----
function M.widget(name)
  local section = type(config[name]) == "table" and config[name] or {}
  local app = type(config.appearance) == "table" and config.appearance or {}

  local style = {}
  style.font       = type(section.font) == "string" and section.font or app.font or DEFAULT_FONT
  style.accent     = normalizeAccent(type(section.accent) == "string" and section.accent or app.accent)
  style.transparency = clamp(toInt(section.transparency, app.transparency or 30), 0, 100)
  style.fill       = fillFor(style.transparency)
  local barVal = type(section.bar) ~= "nil" and section.bar or app.bar
  style.bar        = barVal == "ascii" and "ascii" or "segments"
  style.glyphs     = resolveGlyphs(type(section.glyphs) ~= "nil" and section.glyphs or app.glyphs)
  style.width      = clamp(toInt(section.width, app.width or 260), 120, 2000)
  style.radius     = clamp(toInt(section.radius, app.radius or 16), 0, 128)
  style.segments   = clamp(toInt(section.segments, app.segments or 16), 4, 64)
  style.ascii_cells= clamp(toInt(section.ascii_cells, app.ascii_cells or 18), 8, 64)
  style.update_ms  = clamp(toInt(section.update_ms, 1000), 500, 300000)
  style.min_height = clamp(toInt(section.min_height, app.min_height or 0), 0, 4000)
  style.justify    = type(section.justify) == "string" and section.justify or app.justify
  -- пробрасываем остальные ключи секции (disk_path, rows, show_swap, show_temp, …)
  for k, v in pairs(section) do
    if style[k] == nil then
      style[k] = v
    end
  end
  -- наложить пользовательский конфиг, если доступен
  style = applyUserConfig(style, readUserConfig(name, section))
  if name == "github" then
    style.update_ms = clamp(style.update_ms, 180000, 300000)
  end
  return style
end

-- Возвращает цвет с прозрачностью alpha (0..1): "primary/0.3" или "#rrggbbaa".
function M.withAlpha(color, alpha)
  local a = clamp(tonumber(alpha) or 1, 0, 1)
  if color == "primary" then
    return string.format("primary/%g", a)
  end
  if type(color) == "string" then
    if #color == 7 and color:match("^#%x%x%x%x%x%x$") then
      return string.format("%s%02x", color, math.floor(a * 255 + 0.5))
    end
    if #color == 9 and color:match("^#%x%x%x%x%x%x%x%x$") then
      local base = (tonumber(color:sub(8, 9), 16) or 255) / 255
      local byte = math.floor(base * a * 255 + 0.5)
      return string.format("%s%02x", color:sub(1, 7), byte)
    end
  end
  return color
end

-- перевод строки интерфейса (translations/<lang>.json); при отсутствии
-- noctalia.tr возвращает сам ключ
function M.tr(key)
  if type(noctalia) == "table" and type(noctalia.tr) == "function" then
    local ok, value = pcall(noctalia.tr, key)
    if ok and type(value) == "string" and value ~= "" then return value end
  end
  return key
end

-- разметка -------------------------------------------------------------
local function label(props)
  props.fontFamily = props.fontFamily or DEFAULT_FONT
  return ui.label(props)
end

function M.card(style, children)
  local props = {
    width = style.width,
    padding = PAD,
    gap = 10,
    align = "start",
    fill = style.fill,
    radius = style.radius,
    onClick = "onCardClick",
  }
  if style.min_height and style.min_height > 0 then
    props.minHeight = style.min_height
  end
  if style.justify and style.justify ~= "" then
    props.justify = style.justify
  end
  return ui.column(props, children)
end

function M.header(style, title, tag, opts)
  local bracketColor = "on_surface_variant"
  local contentW = style.width - BORDER_W
  local indicatorFill = type(opts) == "table" and opts.fill or style.accent
  return ui.row({ width = contentW, gap = 4, align = "center" }, {
    ui.box({ width = 3, height = 12, radius = 1, fill = indicatorFill }),
    label({ text = "[", fontSize = 11, fontWeight = "bold", color = bracketColor }),
    label({ text = title, fontSize = 11, fontWeight = "bold", color = style.accent }),
    label({ text = "]", fontSize = 11, fontWeight = "bold", color = bracketColor }),
    ui.box({ height = 1, flexGrow = 1, fill = "outline_variant/0.5" }),
    label({ text = "[", fontSize = 10, fontWeight = "bold", color = bracketColor }),
    label({ text = tag, fontSize = 10, fontWeight = "bold", color = bracketColor }),
    label({ text = "]", fontSize = 10, fontWeight = "bold", color = bracketColor }),
  })
end

-- Цветная строка ASCII-арта: runs = { { text = "...", kind = "base"|"accent"|"muted" }, ... }.
-- Сегменты рисуются отдельными моноширинными label'ами в ui.row с нулевым gap;
-- пробелы остаются в начале сегмента, поэтому колонки не съезжают.
local ART_KINDS = {
  base = "on_surface",
  muted = "on_surface_variant",
}

function M.artRow(style, runs, width)
  local children = {}
  local n = 0
  for _, run in ipairs(runs or {}) do
    if type(run) == "table" and type(run.text) == "string" and run.text ~= "" then
      local kind = run.kind or "base"
      local color = kind == "accent" and style.accent or ART_KINDS[kind] or "on_surface"
      n = n + 1
      children[n] = label({
        text = run.text,
        fontSize = 11,
        fontFamily = style.font,
        color = color,
      })
    end
  end
  if n == 0 then
    children[1] = label({
      text = " ",
      fontSize = 11,
      fontFamily = style.font,
      color = "on_surface",
    })
  end
  return ui.row({ width = width, gap = 0, align = "center", justify = "center" }, children)
end

-- Плотный блок ASCII-арта: строки идут вплотную (gap = 0), без 10-пиксельных
-- разрывов между ними.
function M.artBlock(style, rows, width)
  local nodes = {}
  for i, row in ipairs(rows or {}) do
    nodes[i] = M.artRow(style, row, width)
  end
  return ui.column({ width = width, gap = 0, align = "start" }, nodes)
end

function M.metricRow(style, name, value, nameColor)
  local contentW = style.width - BORDER_W
  return ui.row({ width = contentW, align = "center", justify = "space_between" }, {
    label({ text = name, fontSize = 12, fontWeight = "bold", color = nameColor }),
    label({ text = value, fontSize = 12, color = "on_surface" }),
  })
end

function M.segmentsBar(style, frac, width)
  local active = math.floor(frac * style.segments + 0.5)
  local segs = {}
  local w = width or style.width - BORDER_W
  for i = 1, style.segments do
    segs[i] = ui.box({
      height = 7,
      radius = 2,
      flexGrow = 1,
      fill = i <= active and style.accent or "outline_variant/0.25",
    })
  end
  return ui.row({ width = w, gap = 2, align = "center" }, segs)
end

function M.asciiBar(style, frac, width)
  local bank = style.glyphs
  local filled = math.max(0, math.min(style.ascii_cells, math.floor(frac * style.ascii_cells + 0.5)))
  local text = "[" .. string.rep(bank.fill, filled) .. string.rep(bank.empty, style.ascii_cells - filled) .. "]"
  return label({ text = text, fontSize = 12, color = "on_surface_variant", width = width or nil })
end

function M.bar(style, frac, width)
  if style.bar == "ascii" then return M.asciiBar(style, frac, width) end
  return M.segmentsBar(style, frac, width)
end

function M.sparkline(style, values)
  local bank = type(config.sparkline) == "table" and config.sparkline or { "▁", "▂", "▃", "▄", "▅", "▆", "▇", "█" }
  local n = #bank
  local glyphs = {}
  for _, v in ipairs(values) do
    local f = clamp(tonumber(v) or 0, 0, 1)
    local idx = math.floor(f * n + 0.5)
    if idx < 1 then idx = 1 end
    if idx > n then idx = n end
    table.insert(glyphs, bank[idx])
  end
  return label({ text = table.concat(glyphs), fontSize = 12, color = "on_surface_variant" })
end

-- форматеры ------------------------------------------------------------
M.format = {}
local GIB = 1024 * 1024 * 1024

function M.format.gbFromMb(mb)
  local v = tonumber(mb) or 0
  return string.format("%.1f GB", v / 1024)
end

function M.format.gbFromBytes(bytes)
  local v = tonumber(bytes) or 0
  return string.format("%.1f GB", v / GIB)
end

function M.format.pct(n)
  local v = tonumber(n) or 0
  return string.format("%d%%", math.floor(clamp(v, 0, 100) + 0.5))
end

function M.format.rate(bps)
  local v = tonumber(bps) or 0
  if v < 1024 then return string.format("%.0f B/s", v) end
  if v < 1024 * 1024 then return string.format("%.1f KB/s", v / 1024) end
  return string.format("%.1f MB/s", v / (1024 * 1024))
end

function M.format.uptime(seconds)
  local s = math.floor(tonumber(seconds) or 0)
  local d = math.floor(s / 86400); s = s % 86400
  local h = math.floor(s / 3600); s = s % 3600
  local m = math.floor(s / 60)
  if d > 0 then return string.format("%dd %02dh %02dm", d, h, m) end
  if h > 0 then return string.format("%dh %02dm", h, m) end
  return string.format("%dm", m)
end

function M.format.uptimeShort(seconds)
  local s = math.floor(tonumber(seconds) or 0)
  local d = math.floor(s / 86400); s = s % 86400
  local h = math.floor(s / 3600)
  if d > 0 then return string.format("%dd%02dh", d, h) end
  return string.format("%dh", h)
end

-- Обрезает строку до maxChars символов с многоточием (для имён оборудования).
function M.format.fit(text, maxChars)
  local s = tostring(text or "")
  if maxChars <= 0 then return "" end
  if #s <= maxChars then return s end
  if maxChars <= 3 then return string.sub(s, 1, maxChars) end
  return string.sub(s, 1, maxChars - 3) .. "..."
end

-- Форматирует байты как B / KB / MB / GB (для накопленного трафика).
function M.format.bytes(n)
  local v = tonumber(n) or 0
  if v < 1024 then return string.format("%d B", math.floor(v + 0.5)) end
  if v < 1024 * 1024 then return string.format("%.1f KB", v / 1024) end
  if v < 1024 * 1024 * 1024 then return string.format("%.1f MB", v / (1024 * 1024)) end
  return string.format("%.1f GB", v / (1024 * 1024 * 1024))
end

-- Сокращает модель CPU: убирает бренды и лишние слова, обрезает под maxChars.
function M.format.shortCpu(text, maxChars)
  local s = tostring(text or "")
  if s == "" then return s end
  s = s:gsub("%(%w+%)", "")
  s = s:gsub("12th Gen ", "")
  s = s:gsub("Intel(R) ", "")
  s = s:gsub("Intel ", "")
  s = s:gsub("AMD ", "")
  s = s:gsub("Ryzen ", "R ")
  s = s:gsub("Core%(TM%) ", "")
  s = s:gsub("Core ", "")
  s = s:gsub("Processor", "")
  s = s:gsub("CPU", "")
  s = s:gsub("%s+", " ")
  s = s:gsub("^%s+", ""):gsub("%s+$", "")
  return M.format.fit(s, maxChars or 24)
end

return M