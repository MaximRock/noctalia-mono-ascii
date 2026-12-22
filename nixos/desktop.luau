--!nonstrict
-- usage: TUI-карточка в стиле mono-ascii — NIXOS // SYSTEM:
-- overview (поколение + возраст, размер /nix/store, бар и свободное место /nix,
-- версия NixOS + ядро, предупреждение о необходимой перезагрузке) и breakdown
-- по клику (GEN, REBUILT, STORE, CLOSURE, NIXOS, KERNEL, BOOT, FS).
-- Настройки — из lib/config.luau (копия shared/config.luau) (секция nixos + appearance).
-- Требует plugin_api 24 (argv-вариант noctalia.runAsync для readlink/stat/du/nix).

local mono = require("./lib/mono_ascii.luau")
local view = mono.widget("nixos")
local WIDTH = view.width

local GIB = 1024 * 1024 * 1024
local MIB = 1024 * 1024
local PROFILE_DIR = "/nix/var/nix/profiles"
local STORE_DIR = "/nix/store"

local META_ARGV = {
  "/bin/sh", "-c",
  [[link=$(readlink /nix/var/nix/profiles/system 2>/dev/null) || exit 1
name=${link##*/}
gen=${name#system-}
gen=${gen%-link}
case "$link" in
  /*) path=$link ;;
  *) path=/nix/var/nix/profiles/$link ;;
esac
ts=$(stat -c %Y "$path" 2>/dev/null) || ts=
cur=$(readlink -f /run/current-system 2>/dev/null) || cur=
boot=$(readlink -f /run/booted-system 2>/dev/null) || boot=
printf '%s\n%s\n%s\n%s\n' "$gen" "$ts" "$cur" "$boot"]],
}
local STORE_ARGV = {
  "/bin/sh", "-c",
  "du -s -B1 /nix/store 2>/dev/null; ls -1 /nix/store 2>/dev/null | wc -l",
}
local CLOSURE_ARGV = {
  "nix", "path-info", "--closure-size", "/run/current-system",
}

-- переменные состояния
local mode = 0
local version = nil
local kernel = nil
local generationsKept = nil
local fs = nil

local meta = {
  generation = nil,
  rebuiltAt = nil,
  currentTarget = nil,
  bootedTarget = nil,
  rebootPending = false,
  failed = false,
  checked = false,
}
local metaBusy = false

local storeBytes = nil
local storePaths = nil
local storeMeasuredAt = nil
local storeGeneration = nil
local storeBusy = false
local storeFailed = false
local storeRetryAt = 0

local closureBytes = nil
local closureGeneration = nil
local closureAttemptedGeneration = nil
local closureBusy = false
local closureFailed = false

-- forward declarations: асинхронные callback'и и рендер ссылаются друг на друга
local render
local refreshMeta
local maybeRefreshStore
local maybeRefreshClosure
local saveCache

-- утилиты --------------------------------------------------------------
local function clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

local function nowSec()
  if type(noctalia) == "table" and type(noctalia.nowMs) == "function" then
    local ok, ms = pcall(noctalia.nowMs)
    if ok and type(ms) == "number" then return ms / 1000 end
  end
  return os.time()
end

local function fmtGib(bytes)
  local v = tonumber(bytes) or 0
  if v >= GIB then return string.format("%.1fG", v / GIB) end
  if v >= MIB then return string.format("%.0fM", v / MIB) end
  if v >= 1024 then return string.format("%.0fK", v / 1024) end
  return string.format("%dB", math.floor(v + 0.5))
end

local function ageShort(seconds)
  local s = math.max(0, math.floor(tonumber(seconds) or 0))
  if s < 60 then return string.format("%ds", s) end
  local m = math.floor(s / 60)
  if m < 60 then return string.format("%dm", m) end
  local h = math.floor(m / 60)
  if h < 24 then return string.format("%dh", h) end
  local d = math.floor(h / 24)
  if d < 365 then return string.format("%dd", d) end
  return string.format("%dy", math.floor(d / 365))
end

local function formatDate(ts)
  if type(noctalia) == "table" and type(noctalia.formatTime) == "function" then
    local ok, s = pcall(noctalia.formatTime, "%Y-%m-%d %H:%M", ts)
    if ok and type(s) == "string" and s ~= "" then return s end
  end
  local ok, s = pcall(os.date, "%Y-%m-%d %H:%M", ts)
  if ok and type(s) == "string" and s ~= "" then return s end
  return tostring(ts)
end

local function readTrimmed(path)
  if type(noctalia) ~= "table" or type(noctalia.readFile) ~= "function" then return nil end
  local ok, raw = pcall(noctalia.readFile, path)
  if not ok or type(raw) ~= "string" then return nil end
  local value = raw:gsub("^%s+", ""):gsub("%s+$", "")
  if value == "" then return nil end
  return value
end

local function countGenerations()
  if type(noctalia) ~= "table" or type(noctalia.listDir) ~= "function" then return nil end
  local ok, entries = pcall(noctalia.listDir, PROFILE_DIR)
  if not ok or type(entries) ~= "table" then return nil end
  local count = 0
  for _, name in ipairs(entries) do
    if type(name) == "string" and name:match("^system%-%d+%-link$") then
      count = count + 1
    end
  end
  return count
end

local function readFsUsage()
  if type(noctalia) ~= "table" or type(noctalia.diskStats) ~= "function" then return nil end
  local ok, ds = pcall(noctalia.diskStats, STORE_DIR)
  if not ok or type(ds) ~= "table" then return nil end
  local total = tonumber(ds.totalBytes) or 0
  if total <= 0 then return nil end
  local freeBytes = tonumber(ds.freeBytes) or 0
  local available = tonumber(ds.availableBytes) or freeBytes
  local used = math.max(0, total - freeBytes)
  local frac = clamp(used / total, 0, 1)
  local pct = tonumber(ds.usagePercent)
  if pct == nil then pct = math.floor(frac * 100 + 0.5) end
  return {
    total = total,
    used = used,
    free = available,
    frac = frac,
    pct = pct,
  }
end

-- персистентный кэш размера /nix/store в pluginDataDir()/cache.json ------
local cachePath = nil
do
  if type(noctalia) == "table" and type(noctalia.pluginDataDir) == "function" then
    local ok, dir = pcall(noctalia.pluginDataDir)
    if ok and type(dir) == "string" and dir ~= "" then
      cachePath = dir .. "/cache.json"
    end
  end
end

local function loadCache()
  if cachePath == nil then return end
  if type(noctalia) ~= "table"
    or type(noctalia.readFile) ~= "function"
    or type(noctalia.json) ~= "table"
    or type(noctalia.json.decode) ~= "function" then
    return
  end
  local ok, raw = pcall(noctalia.readFile, cachePath)
  if not ok or type(raw) ~= "string" or raw == "" then return end
  local okJson, data = pcall(noctalia.json.decode, raw)
  if not okJson or type(data) ~= "table" then return end
  if type(data.storeBytes) == "number" and data.storeBytes > 0 then
    storeBytes = data.storeBytes
    storePaths = type(data.paths) == "number" and data.paths or nil
    storeMeasuredAt = type(data.measuredAt) == "number" and data.measuredAt or nil
    storeGeneration = type(data.generation) == "number" and data.generation or nil
  end
end

saveCache = function()
  if cachePath == nil or storeBytes == nil then return end
  if type(noctalia) ~= "table"
    or type(noctalia.writeFile) ~= "function"
    or type(noctalia.json) ~= "table"
    or type(noctalia.json.encode) ~= "function" then
    return
  end
  local payload = {
    version = 1,
    storeBytes = storeBytes,
    paths = storePaths,
    measuredAt = storeMeasuredAt,
    generation = storeGeneration,
  }
  local ok, encoded = pcall(noctalia.json.encode, payload)
  if not ok or type(encoded) ~= "string" then return end
  pcall(noctalia.writeFile, cachePath, encoded)
end

-- разметка -------------------------------------------------------------
local function label(props)
  props.fontFamily = props.fontFamily or view.font
  return ui.label(props)
end

local function tagText()
  local prefix = mono.tr("tag_gen")
  if meta.generation ~= nil then
    return string.format("%s %d", prefix, meta.generation)
  end
  if meta.failed then
    return string.format("%s N/A", prefix)
  end
  return string.format("%s ...", prefix)
end

local function header()
  return mono.header(view, mono.tr("title"), tagText())
end

local function metricRow(name, value, nameColor)
  return mono.metricRow(view, name, value, nameColor)
end

-- Компактная строка детального вида: шрифт 11, чтобы длинные значения
-- (версия NixOS, дата сборки) помещались в карточку шириной 260 px.
local function compactRow(name, value, nameColor)
  local contentW = WIDTH - 28
  return ui.row({ width = contentW, gap = 4, align = "center", justify = "space_between" }, {
    label({ text = name, fontSize = 11, fontWeight = "bold", color = nameColor }),
    label({ text = value, fontSize = 11, color = "on_surface" }),
  })
end

local function bar(frac)
  return mono.bar(view, frac)
end

local function storeText()
  if storeBytes ~= nil then return fmtGib(storeBytes) end
  if storeFailed and not storeBusy then return "N/A" end
  return "..."
end

local function storeDetailText()
  if storeBytes == nil then return storeText() end
  local text = fmtGib(storeBytes)
  if storePaths ~= nil then
    text = string.format("%s · %d %s", text, storePaths, mono.tr("paths_unit"))
  end
  return text
end

local function genOverviewText(now)
  if meta.generation == nil then
    if meta.failed then return "N/A" end
    return "..."
  end
  local text = tostring(meta.generation)
  if meta.rebuiltAt ~= nil then
    text = text .. " · " .. ageShort(math.max(0, now - meta.rebuiltAt)) .. " " .. mono.tr("ago")
  end
  return text
end

local function genDetailText()
  if meta.generation == nil then
    if meta.failed then return "N/A" end
    return "..."
  end
  local parts = { tostring(meta.generation) }
  if generationsKept ~= nil then
    parts[#parts + 1] = string.format("%s %d", mono.tr("kept_label"), generationsKept)
  end
  return table.concat(parts, " · ")
end

local function rebuiltDetailText()
  if meta.rebuiltAt ~= nil then return formatDate(meta.rebuiltAt) end
  if meta.failed then return "N/A" end
  return "..."
end

local function closureText()
  if meta.generation == nil then return meta.failed and "N/A" or "..." end
  if closureBytes ~= nil and closureGeneration == meta.generation then
    return fmtGib(closureBytes)
  end
  if closureFailed and not closureBusy then return "N/A" end
  return "..."
end

local function footerText()
  local parts = {}
  if view.show_version and version ~= nil then parts[#parts + 1] = version end
  if view.show_kernel and kernel ~= nil then parts[#parts + 1] = kernel end
  if #parts == 0 then return "" end
  local text = table.concat(parts, " · ")
  local maxChars = math.max(10, math.floor((WIDTH - 28) / 6))
  return mono.format.fit(text, maxChars)
end

local function isNoData()
  return meta.checked and meta.failed
    and meta.generation == nil and meta.rebuiltAt == nil
    and version == nil and storeBytes == nil
end

local function overviewChildren(now)
  local children = { header() }
  table.insert(children, metricRow(mono.tr("gen_label"), genOverviewText(now), "on_surface_variant"))
  table.insert(children, metricRow(mono.tr("store_label"), storeText(), "on_surface_variant"))

  if view.show_fs and fs ~= nil then
    table.insert(children, bar(fs.frac))
    table.insert(children, label({
      text = string.format("%s %s · %d%%", mono.tr("free_label"), fmtGib(fs.free), math.floor(fs.pct + 0.5)),
      fontSize = 10,
      color = "on_surface_variant",
    }))
  end

  local footer = footerText()
  if footer ~= "" then
    table.insert(children, label({ text = footer, fontSize = 10, color = "on_surface_variant" }))
  end

  if meta.rebootPending then
    table.insert(children, label({
      text = mono.tr("reboot_needed"),
      fontSize = 10,
      fontWeight = "bold",
      color = view.accent,
    }))
  end
  return children
end

local function detailChildren()
  local children = { header() }
  table.insert(children, compactRow("> " .. mono.tr("gen_label"), genDetailText(), view.accent))
  table.insert(children, compactRow("  " .. mono.tr("rebuilt_label"), rebuiltDetailText(), "on_surface_variant"))
  table.insert(children, compactRow("  " .. mono.tr("store_label"), storeDetailText(), "on_surface_variant"))
  if view.show_closure then
    table.insert(children, compactRow("  " .. mono.tr("closure_label"), closureText(), "on_surface_variant"))
  end
  if view.show_version then
    table.insert(children, compactRow("  " .. mono.tr("nixos_label"), version ~= nil and mono.format.fit(version, 40) or "N/A", "on_surface_variant"))
  end
  if view.show_kernel then
    table.insert(children, compactRow("  " .. mono.tr("kernel_label"), kernel ~= nil and mono.format.fit(kernel, 24) or "N/A", "on_surface_variant"))
  end

  local bootValue = "N/A"
  if meta.currentTarget ~= nil and meta.bootedTarget ~= nil then
    bootValue = meta.rebootPending and mono.tr("reboot_needed") or mono.tr("boot_ok")
  end
  table.insert(children, compactRow("  " .. mono.tr("boot_label"), bootValue,
    meta.rebootPending and view.accent or "on_surface_variant"))

  if view.show_fs and fs ~= nil then
    table.insert(children, compactRow("  " .. mono.tr("fs_label"),
      string.format("%s / %s · %d%%", fmtGib(fs.used), fmtGib(fs.total), math.floor(fs.pct + 0.5)),
      "on_surface_variant"))
  end
  return children
end

render = function()
  if isNoData() then
    desktopWidget.render(mono.card(view, {
      header(),
      label({ text = mono.tr("no_data"), fontSize = 14, fontWeight = "bold", color = "on_surface" }),
    }))
    return
  end
  local now = nowSec()
  if mode == 1 then
    desktopWidget.render(mono.card(view, detailChildren()))
  else
    desktopWidget.render(mono.card(view, overviewChildren(now)))
  end
end

-- асинхронные источники данных -----------------------------------------
refreshMeta = function()
  if metaBusy then return end
  if type(noctalia) ~= "table" or type(noctalia.runAsync) ~= "function" then
    metaBusy = false
    meta.checked = true
    meta.failed = true
    return
  end
  metaBusy = true
  local okCall, accepted = pcall(noctalia.runAsync, META_ARGV, function(res)
    metaBusy = false
    meta.checked = true
    local gen, ts, cur, boot = nil, nil, nil, nil
    if type(res) == "table" and res.exitCode == 0 and not res.timedOut and type(res.stdout) == "string" then
      local lines = {}
      for line in (res.stdout .. "\n"):gmatch("([^\n]*)\n") do
        lines[#lines + 1] = line
      end
      local g = lines[1] and lines[1]:match("^%s*(%d+)%s*$")
      if g then gen = tonumber(g) end
      local t = lines[2] and lines[2]:match("^%s*(%d+)%s*$")
      if t then
        local tn = tonumber(t)
        if tn and tn > 0 then ts = tn end
      end
      if lines[3] ~= nil and lines[3] ~= "" then cur = lines[3] end
      if lines[4] ~= nil and lines[4] ~= "" then boot = lines[4] end
    end
    if gen ~= nil then
      meta.generation = math.floor(gen)
      meta.rebuiltAt = ts ~= nil and math.floor(ts) or nil
      meta.currentTarget = cur
      meta.bootedTarget = boot
      meta.rebootPending = (cur ~= nil and boot ~= nil and cur ~= boot)
      meta.failed = false
      if storeMeasuredAt ~= nil and storeGeneration == nil then
        storeGeneration = meta.generation
        saveCache()
      end
      if view.show_closure then maybeRefreshClosure() end
    else
      if meta.generation == nil then meta.failed = true end
    end
    if meta.generation ~= nil then maybeRefreshStore() end
    render()
  end, 5000)
  if not okCall or not accepted then
    metaBusy = false
    meta.checked = true
    if meta.generation == nil then meta.failed = true end
    render()
  end
end

maybeRefreshClosure = function()
  if not view.show_closure or closureBusy then return end
  local gen = meta.generation
  if gen == nil then return end
  if closureAttemptedGeneration == gen then return end
  if type(noctalia) ~= "table" or type(noctalia.runAsync) ~= "function" then
    closureAttemptedGeneration = gen
    closureFailed = true
    return
  end
  if type(noctalia.commandExists) == "function" then
    local okExists, exists = pcall(noctalia.commandExists, "nix")
    if not okExists or not exists then
      closureAttemptedGeneration = gen
      closureFailed = true
      return
    end
  end
  closureBusy = true
  closureAttemptedGeneration = gen
  closureFailed = false
  local requestedGen = gen
  local okCall, accepted = pcall(noctalia.runAsync, CLOSURE_ARGV, function(res)
    closureBusy = false
    local bytes = nil
    if type(res) == "table" and res.exitCode == 0 and not res.timedOut and type(res.stdout) == "string" then
      local line = res.stdout:match("([^\r\n]+)")
      if line then
        line = line:gsub("%s+$", "")
        local num = line:match("(%d+)$")
        bytes = tonumber(num)
      end
    end
    if bytes ~= nil and bytes > 0 then
      closureBytes = bytes
      closureGeneration = requestedGen
      closureFailed = false
    else
      closureFailed = true
    end
    render()
  end, 10000)
  if not okCall or not accepted then
    closureBusy = false
    closureAttemptedGeneration = nil
    closureFailed = true
  end
end

maybeRefreshStore = function()
  if storeBusy then return end
  if type(noctalia) ~= "table" or type(noctalia.runAsync) ~= "function" then
    storeFailed = true
    return
  end
  local now = nowSec()
  local stale = storeBytes == nil or storeMeasuredAt == nil
    or (now - storeMeasuredAt) * 1000 >= view.store_refresh_ms
  if not stale and meta.generation ~= nil and storeGeneration ~= nil and storeGeneration ~= meta.generation then
    stale = true
  end
  if not stale then return end
  if storeRetryAt > 0 and now < storeRetryAt then return end

  storeBusy = true
  storeRetryAt = 0
  local requestedGen = meta.generation
  local okCall, accepted = pcall(noctalia.runAsync, STORE_ARGV, function(res)
    storeBusy = false
    local nowDone = nowSec()
    local bytes, paths = nil, nil
    if type(res) == "table" and res.exitCode == 0 and not res.timedOut and type(res.stdout) == "string" then
      local out = res.stdout
      local b = out:match("^(%d+)")
      if b then bytes = tonumber(b) end
      local p = out:match("\n%s*(%d+)")
      if p then paths = tonumber(p) end
    end
    if bytes ~= nil and bytes > 0 then
      storeBytes = bytes
      storePaths = paths
      storeMeasuredAt = nowDone
      storeGeneration = meta.generation or requestedGen
      storeFailed = false
      storeRetryAt = 0
      saveCache()
    else
      storeFailed = true
      local retryMs = math.min(view.store_refresh_ms, 60000)
      storeRetryAt = nowDone + retryMs / 1000
    end
    render()
  end, 30000)
  if not okCall or not accepted then
    storeBusy = false
    storeFailed = true
    local retryMs = math.min(view.store_refresh_ms, 60000)
    storeRetryAt = nowSec() + retryMs / 1000
  end
end

-- события и обновление -------------------------------------------------
function onCardClick()
  mode = 1 - mode
  render()
  refreshMeta()
  maybeRefreshStore()
end

function update()
  noctalia.setUpdateInterval(view.update_ms)
  version = readTrimmed("/run/current-system/nixos-version")
  kernel = readTrimmed("/proc/sys/kernel/osrelease")
  generationsKept = countGenerations()
  fs = view.show_fs and readFsUsage() or nil
  refreshMeta()
  maybeRefreshStore()
  if view.show_closure then maybeRefreshClosure() end
  render()
end

loadCache()
update()
