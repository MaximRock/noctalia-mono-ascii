--!nonstrict
-- usage: TUI-карточка в стиле mono-ascii — NET // TRAFFIC:
-- overview (download / upload / total, в духе btop) и полосы по клику (rate).
-- Скорость считается локально по дельтам /proc/net/dev раз в секунду;
-- насыщение полос — от затухающего пика, чтобы прошлые всплески не обнуляли шкалу.
-- Настройки — из lib/config.luau (копия shared/config.luau).

local mono = require("./lib/mono_ascii.luau")

local view = mono.widget("net")
local PEAK_DECAY = 0.85       -- затухание пика за тик (1 с)
local MIN_PEAK_BPS = 1024     -- нижняя граница шкалы полос, 1 KB/s
local MIN_RATE_DT = 0.2       -- минимальный интервал для расчёта скорости, с

local mode = 0
local peak = 0
local peakIface = nil
local prev = nil
local latest = nil

local function label(props)
  props.fontFamily = props.fontFamily or view.font
  return ui.label(props)
end

local function netStats()
  if type(noctalia.systemStats) ~= "function" then return nil end
  local ok, result = pcall(noctalia.systemStats)
  if not ok or type(result) ~= "table" then return nil end
  return result
end

local function nowMs()
  if type(noctalia.nowMs) == "function" then
    local ok, value = pcall(noctalia.nowMs)
    if ok and type(value) == "number" then return value end
  end
  return os.time() * 1000
end

-- /proc/net/dev -> { [iface] = { rx = bytes, tx = bytes } }
local function netDev()
  local ok, raw = pcall(noctalia.readFile, "/proc/net/dev")
  if not ok or type(raw) ~= "string" then return nil end
  local devs = {}
  for line in raw:gmatch("[^\n]+") do
    local name, rest = line:match("^%s*([^:]+):%s*(.*)$")
    if name and rest then
      name = name:gsub("%s+", "")
      local fields = {}
      for f in rest:gmatch("%S+") do
        table.insert(fields, tonumber(f) or 0)
      end
      -- поля: rx_bytes rx_packets errs drop fifo frame compressed multicast tx_bytes ...
      local rx = fields[1] or 0
      local tx = fields[9] or 0
      devs[name] = { rx = rx, tx = tx }
    end
  end
  return devs
end

local function configuredInterface()
  local value = view.interface
  if type(value) ~= "string" then return nil end
  value = value:gsub("^%s+", ""):gsub("%s+$", "")
  return value ~= "" and value or nil
end

-- Интерфейс по накопленным байтам (/proc/net/dev), кроме loopback.
local function busiestDev(devs)
  local best, bestTotal = nil, 0
  for name, d in pairs(devs) do
    if name ~= "lo" and type(d) == "table" then
      local total = (tonumber(d.rx) or 0) + (tonumber(d.tx) or 0)
      if total > bestTotal then
        best = name
        bestTotal = total
      end
    end
  end
  return best
end

-- Запасной выбор интерфейса, если /proc/net/dev недоступен: по текущим ставкам.
local function busiestStatsInterface(interfaces)
  local best, bestRate = nil, -1
  for name, s in pairs(interfaces) do
    if name ~= "lo" and type(s) == "table" then
      local rate = (tonumber(s.rxBytesPerSec) or 0) + (tonumber(s.txBytesPerSec) or 0)
      if rate > bestRate then
        best = name
        bestRate = rate
      end
    end
  end
  return best
end

-- Запасные ставки из systemStats (первый кадр или сбой чтения /proc/net/dev).
local function statsRates(stats, iface)
  local net = stats and stats.net
  if type(net) ~= "table" then return nil, nil end
  local interfaces = net.interfaces
  if iface ~= nil and type(interfaces) == "table" then
    local s = interfaces[iface]
    if type(s) ~= "table" then return nil, nil end
    return tonumber(s.rxBytesPerSec), tonumber(s.txBytesPerSec)
  end
  if iface == nil then
    return tonumber(net.rxBytesPerSec), tonumber(net.txBytesPerSec)
  end
  return nil, nil
end

local function sample()
  local stats = netStats()
  if stats == nil then
    latest = nil
    prev = nil
    peak = 0
    peakIface = nil
    return
  end

  local devs = netDev()
  local interfaces = stats.net and type(stats.net.interfaces) == "table" and stats.net.interfaces or nil

  local iface = configuredInterface()
  if iface == nil and devs then iface = busiestDev(devs) end
  if iface == nil and interfaces then iface = busiestStatsInterface(interfaces) end
  local dev = iface and devs and devs[iface] or nil

  local rx, tx = statsRates(stats, iface)
  local rxKnown = rx ~= nil
  local txKnown = tx ~= nil
  rx = rx or 0
  tx = tx or 0

  if iface ~= nil and dev ~= nil then
    local at = nowMs()
    if prev and prev.iface == iface and at > prev.atMs then
      local dt = (at - prev.atMs) / 1000
      if dt >= MIN_RATE_DT and dev.rx >= prev.rx and dev.tx >= prev.tx then
        rx = (dev.rx - prev.rx) / dt
        tx = (dev.tx - prev.tx) / dt
        rxKnown = true
        txKnown = true
      end
    end
    prev = { iface = iface, rx = dev.rx, tx = dev.tx, atMs = at }
  else
    prev = nil
  end

  if iface ~= peakIface then
    peak = 0
    peakIface = iface
  end

  local top = math.max(rxKnown and rx or 0, txKnown and tx or 0)
  peak = math.max(top, peak * PEAK_DECAY, MIN_PEAK_BPS)

  latest = {
    iface = iface,
    rx = rx,
    tx = tx,
    rxKnown = rxKnown,
    txKnown = txKnown,
    rxBytes = dev and dev.rx or 0,
    txBytes = dev and dev.tx or 0,
    devKnown = dev ~= nil,
  }
end

local function header(tag)
  return mono.header(view, mono.tr("title"), tag or mono.tr("net_tag"))
end

local function card(children)
  return mono.card(view, children)
end

local function metricRow(name, value, nameColor)
  return mono.metricRow(view, name, value, nameColor)
end

local function bar(frac)
  return mono.bar(view, frac)
end

-- Доля для полосы: относительно затухающего пика, но не меньше половины
-- минимальной ячейки бара, чтобы любая ненулевая скорость была видна.
local function rateFrac(v)
  if v <= 0 then return 0 end
  local cells
  if view.bar == "ascii" then
    cells = tonumber(view.ascii_cells) or 18
  else
    cells = tonumber(view.segments) or 16
  end
  cells = math.max(1, cells)
  local frac = peak > 0 and v / peak or 0
  return math.max(0, math.min(1, math.max(frac, 0.5 / cells)))
end

local function trafficText(known, bps, bytes, bytesKnown)
  if not known then return "N/A" end
  local rate = mono.format.rate(bps)
  if bytesKnown then
    return string.format("%s · %s", rate, mono.format.bytes(bytes))
  end
  return rate
end

local function render()
  local cur = latest
  if cur == nil then
    desktopWidget.render(card({
      header(),
      label({ text = mono.tr("no_data"), fontSize = 14, fontWeight = "bold", color = "on_surface" }),
    }))
    return
  end

  local iface = cur.iface
  local rxBps = cur.rx
  local txBps = cur.tx
  local rxKnown = cur.rxKnown
  local txKnown = cur.txKnown
  local rxBytes = cur.rxBytes
  local txBytes = cur.txBytes
  local devKnown = cur.devKnown
  local totalBytes = rxBytes + txBytes

  if mode == 1 then
    desktopWidget.render(card({
      header(iface),
      metricRow("↓ " .. mono.tr("download_label"), rxKnown and mono.format.rate(rxBps) or "N/A", view.accent),
      bar(rxKnown and rateFrac(rxBps) or 0),
      metricRow("↑ " .. mono.tr("upload_label"), txKnown and mono.format.rate(txBps) or "N/A", "on_surface_variant"),
      bar(txKnown and rateFrac(txBps) or 0),
    }))
    return
  end

  desktopWidget.render(card({
    header(iface),
    metricRow("↓ " .. mono.tr("download_label"), trafficText(rxKnown, rxBps, rxBytes, devKnown), view.accent),
    metricRow("↑ " .. mono.tr("upload_label"), trafficText(txKnown, txBps, txBytes, devKnown), "on_surface_variant"),
    metricRow("Σ " .. mono.tr("total_label"), devKnown and mono.format.bytes(totalBytes) or "N/A", "on_surface_variant"),
  }))
end

function onCardClick()
  mode = 1 - mode
  render()
end

function update()
  noctalia.setUpdateInterval(view.update_ms)
  sample()
  render()
end

update()
