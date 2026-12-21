--!nonstrict
-- usage: TUI-карточка в стиле mono-ascii — SYS // TELEMETRY:
-- сводная панель CPU/RAM/DSK/GPU/SWP с uptime, load, net.
-- Настройки — из lib/config.luau (копия shared/config.luau) (секция system + appearance).
-- Требует plugin_api 46 (условно noctalia.setGpuMonitoring при gpu в rows).

local mono = require("./lib/mono_ascii.luau")
local view = mono.widget("system")
local WIDTH = view.width
local GIB = 1024 * 1024 * 1024

local ROW_LABEL_KEYS = {
  cpu = "cpu_row", ram = "ram_row", disk = "disk_row", gpu = "gpu_row", swap = "swap_row",
}
local function rowLabel(kind)
  return mono.tr(ROW_LABEL_KEYS[kind] or kind)
end

local function label(props)
  props.fontFamily = props.fontFamily or view.font
  return ui.label(props)
end

local mode = 0
local gpuRequested = false

local function uptimeSeconds()
  local ok, raw = pcall(noctalia.readFile, "/proc/uptime")
  if not ok or type(raw) ~= "string" then return nil end
  local first = raw:match("([%d%.]+)")
  if not first then return nil end
  return tonumber(first)
end

local function stats()
  if type(noctalia.systemStats) ~= "function" then return nil end
  local ok, result = pcall(noctalia.systemStats)
  if not ok or type(result) ~= "table" then return nil end
  return result
end

local function diskStats(path)
  if type(noctalia.diskStats) ~= "function" then return nil end
  local ok, result = pcall(noctalia.diskStats, path)
  if not ok or type(result) ~= "table" then return nil end
  return result
end

local function requestGpuMonitoring()
  if type(noctalia.setGpuMonitoring) ~= "function" then return false end
  local ok = pcall(noctalia.setGpuMonitoring, true)
  gpuRequested = ok == true
  return gpuRequested
end

local function releaseGpuMonitoring()
  if gpuRequested and type(noctalia.setGpuMonitoring) == "function" then
    pcall(noctalia.setGpuMonitoring, false)
    gpuRequested = false
  end
end

local function header(tag)
  return mono.header(view, mono.tr("title"), tag)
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

-- Собирает одну строку overview: (label, frac, pctStr) или nil, если метрика недоступна.
local function rowStat(kind, stats, ds)
  if kind == "cpu" then
    local cpu = stats and stats.cpu
    local u = cpu and tonumber(cpu.usagePercent)
    if not u then return nil end
    return mono.tr("cpu_row"), u / 100, string.format("%d%%", math.floor(u + 0.5))
  elseif kind == "ram" then
    local ram = stats and stats.ram
    local u = ram and tonumber(ram.usagePercent)
    if not u then return nil end
    return mono.tr("ram_row"), u / 100, string.format("%d%%", math.floor(u + 0.5))
  elseif kind == "disk" then
    local u = ds and tonumber(ds.usagePercent)
    if not u then return nil end
    return mono.tr("disk_row"), u / 100, string.format("%d%%", math.floor(u + 0.5))
  elseif kind == "gpu" then
    local gpu = stats and stats.gpu
    local u = gpu and tonumber(gpu.usagePercent)
    if not u then return nil end
    return mono.tr("gpu_row"), u / 100, string.format("%d%%", math.floor(u + 0.5))
  elseif kind == "swap" then
    local sw = stats and stats.swap
    local used = sw and tonumber(sw.usedMb)
    local total = sw and tonumber(sw.totalMb)
    if not used or not total or total == 0 then return nil end
    local frac = math.max(0, math.min(1, used / total))
    return mono.tr("swap_row"), frac, string.format("%d%%", math.floor(frac * 100 + 0.5))
  end
  return nil
end

local function tagText()
  if view.show_uptime then
    local up = uptimeSeconds()
    return up and string.format(mono.tr("up_prefix") .. " %s", mono.format.uptimeShort(up)) or mono.tr("sys_tag")
  end
  return mono.tr("sys_tag")
end

local function renderOverview(stats, ds)
  local rowsCfg = type(view.rows) == "table" and #view.rows > 0 and view.rows or { "cpu", "ram", "disk", "gpu" }
  local contentW = WIDTH - 2 * 14
  local barW = math.max(24, contentW - 30 - 34 - 2 * 6)   -- имя 30 + процент 34 + два gap 6
  local children = { header(tagText()) }
  for _, kind in ipairs(rowsCfg) do
    local lbl, frac, pctStr = rowStat(kind, stats, ds)
    if lbl then
      local row = ui.row({ width = contentW, gap = 6, align = "center" }, {
        label({ text = lbl, fontSize = 11, fontWeight = "bold", color = "on_surface_variant", width = 30 }),
        mono.bar(view, frac, barW),
        label({ text = pctStr, fontSize = 11, fontWeight = "bold", color = view.accent, width = 34, textAlign = "end" }),
      })
      table.insert(children, row)
    else
      local name = lbl or rowLabel(kind)
      local row = ui.row({ width = contentW, gap = 6, align = "center" }, {
        label({ text = name, fontSize = 11, fontWeight = "bold", color = "on_surface_variant", width = 30 }),
        label({ text = "N/A", fontSize = 11, fontWeight = "bold", color = "on_surface_variant" }),
      })
      table.insert(children, row)
    end
  end
  desktopWidget.render(card(children))
end

local function renderBreakdown(stats, ds)
  local children = { header(tagText()) }

  if view.show_load and stats and stats.loadAvg then
    local load = stats.loadAvg
    table.insert(children, metricRow("> " .. mono.tr("load_label"),
      string.format("%.2f · %.2f · %.2f", tonumber(load[1]) or 0, tonumber(load[2]) or 0, tonumber(load[3]) or 0),
      view.accent))
  end

  if view.show_net and stats and stats.net then
    local net = stats.net
    local rx = tonumber(net.rxBytesPerSec) or 0
    local tx = tonumber(net.txBytesPerSec) or 0
    table.insert(children, metricRow("  " .. mono.tr("net_label"),
      string.format("↓ %s ↑ %s", mono.format.rate(rx), mono.format.rate(tx)),
      "on_surface_variant"))
  end

  if stats and stats.swap then
    local sw = stats.swap
    local used = tonumber(sw.usedMb) or 0
    local total = tonumber(sw.totalMb) or 0
    table.insert(children, metricRow("  " .. mono.tr("swap_label"),
      total > 0 and string.format("%.1f / %.1f GB", used / 1024, total / 1024) or "N/A",
      "on_surface_variant"))
  end

  if ds then
    local total = tonumber(ds.totalBytes) or 0
    local freeBytes = tonumber(ds.freeBytes) or 0
    local free = tonumber(ds.availableBytes) or freeBytes
    table.insert(children, metricRow("  " .. mono.tr("disk_free_label"),
      string.format("%.1f / %.1f GB", free / GIB, total / GIB),
      "on_surface_variant"))
  end

  if view.show_uptime then
    local up = uptimeSeconds()
    table.insert(children, metricRow("  " .. mono.tr("uptime_label"), up and mono.format.uptime(up) or "N/A", "on_surface_variant"))
  end

  desktopWidget.render(card(children))
end

local function render()
  local stats = stats()
  if stats == nil then
    desktopWidget.render(card({
      header(mono.tr("sys_tag")),
      label({ text = mono.tr("no_data"), fontSize = 14, fontWeight = "bold", color = "on_surface" }),
    }))
    return
  end

  local ds = diskStats(view.disk_path)

  if mode == 1 then
    renderBreakdown(stats, ds)
    return
  end

  renderOverview(stats, ds)
end

function onCardClick()
  mode = 1 - mode
  render()
end

function onExit()
  releaseGpuMonitoring()
end

function update()
  noctalia.setUpdateInterval(view.update_ms)
  local rowsCfg = type(view.rows) == "table" and #view.rows > 0 and view.rows or { "cpu", "ram", "disk", "gpu" }
  local needGpu = false
  for _, kind in ipairs(rowsCfg) do
    if kind == "gpu" then needGpu = true break end
  end
  if needGpu then
    requestGpuMonitoring()
  else
    releaseGpuMonitoring()
  end
  render()
end

update()
