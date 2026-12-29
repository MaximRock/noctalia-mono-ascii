--!nonstrict
-- maximrock/saver renderer: builds the ui.* tree for the fullscreen layer
-- ("screen") and the desktop card ("card") from the same model and data.

local model = require("./model.luau")
local mono = require("./lib/mono_ascii.luau")

local M = {}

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

function M.readStats()
  if type(noctalia) ~= "table" or type(noctalia.systemStats) ~= "function" then return nil end
  local ok, stats = pcall(noctalia.systemStats)
  if ok and type(stats) == "table" then return stats end
  return nil
end

function M.readUptime()
  if type(noctalia) ~= "table" or type(noctalia.readFile) ~= "function" then return nil end
  local ok, raw = pcall(noctalia.readFile, "/proc/uptime")
  if not ok or type(raw) ~= "string" then return nil end
  local first = raw:match("^%s*([%d%.]+)")
  local sec = tonumber(first)
  if sec ~= nil and sec >= 0 then return sec end
  return nil
end

function M.fetchGeneration(cb)
  local done = false
  local function finish(gen)
    if done then return end
    done = true
    if type(cb) == "function" then cb(gen) end
  end
  if type(noctalia) ~= "table" or type(noctalia.runAsync) ~= "function" then
    finish(nil)
    return
  end
  local ok = pcall(noctalia.runAsync, { "readlink", "/nix/var/nix/profiles/system" }, function(res)
    local gen = nil
    if type(res) == "table" and res.exitCode == 0 and not res.timedOut and type(res.stdout) == "string" then
      gen = model.parseGeneration(res.stdout)
    end
    finish(gen)
  end)
  if not ok then finish(nil) end
end

local function clockBlock(view, h, m, s, animate, sizes, contentW)
  local rows = model.clockRows(h, m)
  local colonColor = view.accent
  local colonAlpha = model.colonAlpha(s, animate)
  if colonAlpha ~= nil then colonColor = mono.withAlpha(view.accent, colonAlpha) end
  local nodes = {}
  for r = 1, model.DIGIT_ROWS do
    local row = rows[r]
    nodes[r] = ui.row({ align = "center", justify = "center", gap = 0 }, {
      label(view, {
        text = row.left .. " ",
        fontSize = sizes.digitPx,
        fontWeight = "bold",
        color = "on_surface",
      }),
      label(view, {
        text = row.colon,
        fontSize = sizes.digitPx,
        fontWeight = "bold",
        color = colonColor,
      }),
      label(view, {
        text = " " .. row.right,
        fontSize = sizes.digitPx,
        fontWeight = "bold",
        color = "on_surface",
      }),
    })
  end
  return ui.column({ width = contentW, align = "center", gap = 0 }, nodes)
end

local function barBlock(view, caption, total, past, s, animate, sizes, contentW, withTicks)
  local cells = model.barCells(total, past, s, animate)
  local runs = {}
  local function addCell(ch, color)
    local last = runs[#runs]
    if last ~= nil and last.color == color then
      last.text = last.text .. ch
    else
      runs[#runs + 1] = { text = ch, color = color }
    end
  end
  for i = 1, total do
    local cell = cells[i]
    local color
    if cell.tone == "wave" then
      color = mono.withAlpha(view.accent, cell.alpha)
    elseif cell.tone == "marker" then
      color = cell.alpha ~= nil and mono.withAlpha(view.accent, cell.alpha) or view.accent
    elseif cell.tone == "future" then
      color = "on_surface_variant/0.3"
    else
      color = "on_surface"
    end
    addCell(cell.ch, color)
  end
  local runNodes = {}
  for i, run in ipairs(runs) do
    runNodes[i] = label(view, {
      text = run.text,
      fontSize = sizes.barPx,
      color = run.color,
    })
  end
  local paddedCaption = caption .. string.rep(" ", math.max(0, 5 - model.utf8Len(caption)))
  local barRow = ui.row({ width = contentW, gap = 6, align = "center", justify = "center" }, {
    label(view, {
      text = paddedCaption,
      fontSize = sizes.barPx,
      fontWeight = "bold",
      color = "on_surface_variant",
    }),
    ui.row({ gap = 0, align = "center" }, runNodes),
  })
  local nodes = { barRow }
  if withTicks then
    nodes[#nodes + 1] = ui.row({ width = contentW, gap = 6, align = "center", justify = "center" }, {
      label(view, {
        text = string.rep(" ", 5),
        fontSize = sizes.barPx,
        color = "on_surface_variant",
      }),
      label(view, {
        text = model.dayTicks(total),
        fontSize = sizes.barPx,
        color = "on_surface_variant/0.5",
      }),
    })
  end
  return ui.column({ width = contentW, align = "center", gap = 2 }, nodes)
end

local function statsText(view, data)
  local parts = {}
  local gen = data.generation
  if gen ~= nil then
    parts[#parts + 1] = mono.tr("gen_word") .. " " .. tostring(gen)
  end
  local up = tonumber(data.uptime)
  if up ~= nil and up >= 0 then
    parts[#parts + 1] = mono.tr("up_word") .. " " .. model.fmtUptime(up)
  end
  local stats = type(data.stats) == "table" and data.stats or nil
  if stats ~= nil then
    local cpu = stats.cpu and tonumber(stats.cpu.usagePercent)
    if cpu ~= nil then
      parts[#parts + 1] = mono.tr("cpu_word") .. " " .. string.format("%d%%", math.floor(model.clamp(cpu, 0, 100) + 0.5))
    end
    local ram = stats.ram
    if ram ~= nil and tonumber(ram.usedMb) ~= nil and tonumber(ram.totalMb) ~= nil then
      parts[#parts + 1] = mono.tr("ram_word") .. " " .. string.format("%.1fG", tonumber(ram.usedMb) / 1024)
    end
    local net = stats.net
    if net ~= nil then
      local rx = tonumber(net.rxBytesPerSec)
      local tx = tonumber(net.txBytesPerSec)
      if rx ~= nil or tx ~= nil then
        parts[#parts + 1] = mono.tr("net_word") .. " " .. model.fmtRate((rx or 0) + (tx or 0))
      end
    end
  end
  return table.concat(parts, " · ")
end

local function footerNodes(view, data, h, m, s, sizes, contentW, showStats, mode)
  local left = showStats and statsText(view, data) or ""
  local remain = model.midnightRemain(h, m, s)
  local rh = math.floor(remain / 3600)
  local rm = math.floor((remain % 3600) / 60)
  local right = mono.tr("midnight_in") .. " " .. string.format("%02d:%02d", rh, rm)
  local function footLabel(text)
    return label(view, { text = text, fontSize = sizes.footerPx, color = "on_surface_variant" })
  end
  local fits = model.footerFits(left, right, sizes.footerPx, contentW)
  local footer
  if mode == "card" and left ~= "" and not fits then
    footer = ui.column({ width = contentW, gap = 2 }, {
      footLabel(left),
      ui.row({ width = contentW, justify = "end" }, { footLabel(right) }),
    })
  elseif left == "" then
    footer = ui.row({ width = contentW, justify = "end" }, { footLabel(right) })
  else
    footer = ui.row({ width = contentW, align = "center", justify = "space_between" }, {
      footLabel(left),
      footLabel(right),
    })
  end
  local sepText = string.rep("─", math.max(8, math.floor(contentW / (sizes.footerPx * model.CHAR_EM))))
  local sepRow = ui.row({ width = contentW, justify = "center" }, {
    label(view, { text = sepText, fontSize = sizes.footerPx, color = "on_surface_variant/0.3" }),
  })
  return sepRow, footer
end

function M.tree(view, mode, data)
  local info = type(data) == "table" and data or {}
  local t = type(info.time) == "table" and info.time or M.nowTable()
  local animate = view.animate ~= false
  local showStats = view.show_stats ~= false
  local h, m, s = model.timeParts(t)
  local day = tonumber(t.day) or 1
  local month = tonumber(t.month) or 1
  local year = tonumber(t.year) or 1970
  local week = model.isoWeek(t)
  local dateText = string.format("%02d.%02d.%04d", day, month, year)
  local dateTag = weekdayText(t.wday) .. " " .. dateText .. " · " .. mono.tr("week_word") .. " " .. tostring(week)
  local isCard = mode == "card"
  local sizes = isCard
    and model.cardSizes(info.width or view.width)
    or model.screenSizes(info.width, info.height)
  local contentW = sizes.contentW

  local clock = clockBlock(view, h, m, s, animate, sizes, contentW)
  local dayBlock = barBlock(view, mono.tr("day_word"), model.DAY_CELLS, model.dayPast(h, m), s, animate, sizes, contentW, true)
  local hourBlock = barBlock(view, mono.tr("hour_word"), model.HOUR_CELLS, model.hourPast(m), s, animate, sizes, contentW, false)
  local sepRow, footerRow = footerNodes(view, info, h, m, s, sizes, contentW, showStats, mode)

  if isCard then
    local inner = ui.column({ width = contentW, align = "start", gap = sizes.cardGap }, {
      mono.header(view, mono.tr("card_title"), dateTag),
      clock,
      dayBlock,
      hourBlock,
      sepRow,
      footerRow,
    })
    return mono.card(view, { inner })
  end

  local header = ui.row({ width = contentW, align = "center", justify = "space_between" }, {
    label(view, {
      text = "[ " .. mono.tr("title") .. " ]",
      fontSize = sizes.headerPx,
      fontWeight = "bold",
      color = "on_surface_variant",
    }),
    label(view, {
      text = "[ " .. dateTag .. " ]",
      fontSize = sizes.headerPx,
      fontWeight = "bold",
      color = "on_surface_variant",
    }),
  })
  local cursorColor = view.accent
  if animate and (s % 2 == 1) then cursorColor = mono.withAlpha(view.accent, 0.25) end
  local hint = ui.row({ width = contentW, align = "center", gap = 8 }, {
    label(view, { text = "▌", fontSize = sizes.hintPx, color = cursorColor }),
    label(view, { text = mono.tr("wake_hint"), fontSize = sizes.hintPx, color = "on_surface_variant/0.6" }),
  })
  local bars = ui.column({ width = contentW, align = "center", gap = sizes.lineGap }, { dayBlock, hourBlock })
  local footer = ui.column({ width = contentW, align = "center", gap = sizes.lineGap }, { sepRow, footerRow })
  local middle = ui.column({
    width = contentW,
    align = "center",
    justify = "center",
    flexGrow = 1,
    gap = sizes.sectionGap,
  }, { clock, bars, footer })
  return ui.column({
    fill = "surface",
    flexGrow = 1,
    paddingH = sizes.padH,
    paddingV = sizes.padV,
    align = "center",
  }, { header, middle, hint })
end

return M
