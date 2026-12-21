--!nonstrict
-- usage: TUI-карточка в стиле mono-ascii — GPU // USAGE:
-- overview (загрузка + бар + футер temp · VRAM + строка модели GPU) и breakdown
-- по клику (USAGE, TEMP, VRAM).
-- Настройки — из lib/config.luau (копия shared/config.luau) (секция gpu + appearance).
-- Требует plugin_api 46 (noctalia.setGpuMonitoring).

local mono = require("./lib/mono_ascii.luau")
local view = mono.widget("gpu")
local WIDTH = view.width
local GIB = 1024 * 1024 * 1024

-- ===== Модель GPU =====
-- API Noctalia отдаёт только usage/temp/vram, без имени GPU. Поэтому модель
-- определяется из sysfs/udev: /sys/class/drm/cardN/device/uevent (DRIVER,
-- PCI_SLOT_NAME) + /run/udev/data/+pci:<slot> (те же ID_*_FROM_DATABASE, что
-- у `udevadm info`). Приоритет — у дискретной карты с VRAM; fallback —
-- /proc/driver/nvidia/gpus/*/information и драйвер-лейбл. `model` в настройках
-- по-прежнему переопределяет автоопределение.

local GPU_MODEL = nil
local GPU_MODEL_RESOLVED = false

local function readText(path)
  if type(noctalia.readFile) ~= "function" then return nil end
  local ok, content = pcall(noctalia.readFile, path)
  if ok and type(content) == "string" then return content end
  return nil
end

local function readTrim(path)
  local s = readText(path)
  if not s then return nil end
  s = s:gsub("^%s+", ""):gsub("%s+$", "")
  if s == "" then return nil end
  return s
end

local function listDir(path)
  if type(noctalia.listDir) ~= "function" then return {} end
  local ok, entries = pcall(noctalia.listDir, path)
  if ok and type(entries) == "table" then return entries end
  return {}
end

local function parseKeyValue(text)
  local out = {}
  for line in text:gmatch("[^\n]+") do
    local k, v = line:match("^([^=]+)=(.*)$")
    if k then out[k] = v end
  end
  return out
end

-- /run/udev/data/+pci:<slot>: строки вида "E:ID_MODEL_FROM_DATABASE=...".
local function parseUdevData(text)
  local out = {}
  for line in text:gmatch("[^\n]+") do
    local k, v = line:match("^E:([^=]+)=(.*)$")
    if k then out[k] = v end
  end
  return out
end

local function gpuCards()
  local cards = {}
  for _, name in ipairs(listDir("/sys/class/drm")) do
    local num = name:match("^card(%d+)$")
    if num then
      local dev = "/sys/class/drm/" .. name .. "/device"
      local ueventRaw = readText(dev .. "/uevent")
      local uevent = ueventRaw and parseKeyValue(ueventRaw) or {}
      local driver = uevent.DRIVER or ""
      if driver ~= "simpledrm" then
        -- VRAM: amdgpu (mem_info_vram_total) или дискретный Intel (lmem_total_bytes).
        local vram = tonumber(readTrim(dev .. "/mem_info_vram_total") or "") or 0
        local lmem = tonumber(readTrim(dev .. "/lmem_total_bytes") or "") or 0
        table.insert(cards, {
          num = tonumber(num) or 0,
          name = name,
          dir = dev,
          driver = driver,
          slot = uevent.PCI_SLOT_NAME or "",
          vram = vram + lmem,
        })
      end
    end
  end
  table.sort(cards, function(a, b) return a.num < b.num end)
  return cards
end

local function gpuCardScore(card)
  local score = 0
  if card.vram > 0 then score = score + 100 end
  if card.driver == "nvidia" or card.driver == "nouveau" then
    score = score + 20
  elseif card.driver == "amdgpu" or card.driver == "radeon" then
    score = score + 15
  elseif card.driver == "i915" or card.driver == "xe" then
    score = score + 5
  end
  return score
end

local function pickGpuCard()
  local best, bestScore = nil, -1
  for _, card in ipairs(gpuCards()) do
    local score = gpuCardScore(card)
    if score > bestScore then best, bestScore = card, score end
  end
  return best
end

local function shortVendor(vendor)
  local v = vendor or ""
  if v:find("Advanced Micro Devices", 1, true) or v:find("AMD", 1, true) then return "AMD" end
  if v:find("Intel", 1, true) then return "Intel" end
  if v:find("NVIDIA", 1, true) then return "NVIDIA" end
  return v
end

-- Как в системном табе Noctalia: "Navi 23 [Radeon RX 6600/6600 XT/6600M]" →
-- "AMD Radeon RX 6600/6600 XT/6600M", "Alder Lake-S GT1 [UHD Graphics 770]" →
-- "Intel UHD Graphics 770".
local function formatGpuName(vendor, rawName)
  local name = (rawName or ""):gsub("^%s+", ""):gsub("%s+$", "")
  local open = name:find("[", 1, true)
  local close = name:match(".*()%]")
  if open and close and close > open then
    local before = name:sub(1, open - 1):gsub("^%s+", ""):gsub("%s+$", "")
    local inside = name:sub(open + 1, close - 1)
    local beforeIsModel = before:find("RX", 1, true) or before:find("GTX", 1, true)
      or before:find("RTX", 1, true) or before:find("Arc", 1, true) or before:find("HD ", 1, true)
    name = beforeIsModel and before or inside
  end
  local prefix = shortVendor(vendor)
  if prefix ~= "" and not name:find(prefix, 1, true) then
    name = prefix .. " " .. name
  end
  return name
end

local function udevGpuName(card)
  if not card or card.slot == "" then return nil end
  local raw = readText("/run/udev/data/+pci:" .. card.slot)
  if not raw then return nil end
  local props = parseUdevData(raw)
  local model = props.ID_MODEL_FROM_DATABASE
  if not model or model == "" then return nil end
  return formatGpuName(props.ID_VENDOR_FROM_DATABASE or "", model)
end

local function nvidiaProcName()
  for _, entry in ipairs(listDir("/proc/driver/nvidia/gpus")) do
    local info = readText("/proc/driver/nvidia/gpus/" .. entry .. "/information")
    local model = info and info:match("Model:%s*([^\n]+)")
    if model then
      model = model:gsub("^%s+", ""):gsub("%s+$", "")
      if model ~= "" then return model end
    end
  end
  return nil
end

local function driverLabel(card)
  local d = card and card.driver or ""
  if d == "i915" or d == "xe" then return "Intel GPU (" .. d .. ")" end
  if d == "amdgpu" or d == "radeon" then return "AMD GPU (" .. d .. ")" end
  if d == "nvidia" or d == "nouveau" then return "NVIDIA GPU (" .. d .. ")" end
  if d ~= "" then return d .. " GPU" end
  return nil
end

local function detectGpuModel()
  local card = pickGpuCard()
  local name = udevGpuName(card)
  if not name then name = nvidiaProcName() end
  if not name then name = driverLabel(card) end
  return name
end

local function getGpuModel()
  if GPU_MODEL_RESOLVED then return GPU_MODEL end
  GPU_MODEL_RESOLVED = true
  local override = ""
  if type(view.model) == "string" then
    override = view.model:gsub("^%s+", ""):gsub("%s+$", "")
  end
  if override ~= "" then
    GPU_MODEL = override
    return GPU_MODEL
  end
  local ok, detected = pcall(detectGpuModel)
  GPU_MODEL = ok and detected or nil
  return GPU_MODEL
end

local function label(props)
  props.fontFamily = props.fontFamily or view.font
  return ui.label(props)
end

local gpuRequested = false
local mode = 0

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

local function stats()
  if type(noctalia.systemStats) ~= "function" then return nil end
  local ok, result = pcall(noctalia.systemStats)
  if not ok or type(result) ~= "table" then return nil end
  return result
end

local function header()
  return mono.header(view, mono.tr("title"), mono.tr("gpu_tag"))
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

local function fmtVram(usedBytes, totalBytes)
  local used = tonumber(usedBytes) or 0
  local total = tonumber(totalBytes) or 0
  if total > 0 then
    return string.format("%.1f / %.1f GB", used / GIB, total / GIB)
  end
  return string.format("%.1f GB", used / GIB)
end

local function render()
  local stats = stats()
  if stats == nil then
    desktopWidget.render(card({
      header(),
      label({ text = mono.tr("no_data"), fontSize = 14, fontWeight = "bold", color = "on_surface" }),
    }))
    return
  end

  local gpu = stats.gpu
  local usage = gpu and tonumber(gpu.usagePercent)
  local tempC = gpu and tonumber(gpu.tempC)
  local vramUsed = gpu and tonumber(gpu.vramUsedBytes)
  local vramTotal = gpu and tonumber(gpu.vramTotalBytes)

  local anyGpu = usage ~= nil or tempC ~= nil or vramUsed ~= nil or vramTotal ~= nil
  if not anyGpu then
    desktopWidget.render(card({
      header(),
      label({ text = mono.tr("no_gpu_sensor"), fontSize = 14, fontWeight = "bold", color = "on_surface" }),
    }))
    return
  end

  local frac = usage and math.max(0, math.min(1, usage / 100)) or 0

  if mode == 1 then
    local children = { header() }
    table.insert(children, metricRow("> " .. mono.tr("usage_label"), usage and string.format("%d%%", math.floor(usage + 0.5)) or "N/A", view.accent))
    if view.show_temp then
      table.insert(children, metricRow("  " .. mono.tr("temp_label"), tempC and string.format("%.0f°C", tempC) or "N/A", "on_surface_variant"))
    end
    if view.show_vram then
      table.insert(children, metricRow("  " .. mono.tr("vram_label"), fmtVram(vramUsed, vramTotal), "on_surface_variant"))
    end
    desktopWidget.render(card(children))
    return
  end

  local footerParts = {}
  if tempC then table.insert(footerParts, string.format("%.0f°C", tempC)) end
  if vramUsed and vramTotal and vramTotal > 0 then
    table.insert(footerParts, string.format("%.1f/%.1fG", vramUsed / GIB, vramTotal / GIB))
  elseif vramUsed then
    table.insert(footerParts, string.format("%.1fG", vramUsed / GIB))
  end
  local footer = #footerParts > 0 and table.concat(footerParts, " · ") or ""

  local children = {
    header(),
    metricRow(mono.tr("gpu_tag"), usage and string.format("%d%% %s", math.floor(usage + 0.5), footer) or "N/A", "on_surface_variant"),
    bar(frac),
  }
  local model = getGpuModel()
  if model and model ~= "" then
    table.insert(children, label({ text = mono.format.fit(model, 36), fontSize = 10, color = "on_surface_variant" }))
  end
  desktopWidget.render(card(children))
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
  requestGpuMonitoring()
  render()
end

update()
