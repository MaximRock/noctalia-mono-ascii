--!nonstrict
-- usage: TUI-карточка в стиле mono-ascii — GITHUB // ACTIVITY:
-- overview (вклады за сегодня/неделю, серия, heatmap 16 недель, профиль, событие, SYNCED)
-- и detail по клику (TODAY/WEEK/MONTH/YEAR, STREAK, PROFILE, ACTIVITY, SYNCED).
-- Анимация (animate/fps): пульс индикатора заголовка, волна по активным клеткам heatmap,
-- тикер последних событий в футере и точки SYNCING.
-- Публичные данные GitHub без токена: HTML-календарь + REST profile/events через curl
-- (прямой argv в noctalia.runAsync, без shell). Кэш — pluginDataDir()/github-cache.json.
-- Настройки — из lib/config.luau (копия shared/config.luau) (секция github + appearance).
-- Требует plugin_api 24 (argv-вариант noctalia.runAsync; frame tick доступен с API 18).

local mono = require("./lib/mono_ascii.luau")
local view = mono.widget("github")
local WIDTH = view.width
local CONTENT_W = WIDTH - 28

local UPDATE_MIN_MS = 180000
local UPDATE_MAX_MS = 300000
local FAIL_RETRY_MS = 60000
local RATE_RETRY_MS = 900000
local FETCH_TIMEOUT_MS = 15000
local USER_AGENT = "noctalia-github-widget"
local API_USER_FMT = "https://api.github.com/users/%s"
local API_EVENTS_FMT = "https://api.github.com/users/%s/events/public?per_page=100"
local HTML_CONTRIB_FMT = "https://github.com/users/%s/contributions"
local ACCEPT_JSON = "Accept: application/vnd.github+json"
local ACCEPT_HTML = "Accept-Language: en"
local DEFAULT_FPS = 4
local MAX_DT_MS = 1000
local TICKER_SECONDS = 4
local PULSE_ALPHAS = { 1.0, 0.8, 0.6, 0.45, 0.6, 0.8 }

local mode = 0
local frame = 0
local frameTimer = 0

local data = {
  login = nil,
  days = nil,
  yearTotal = nil,
  profile = nil,
  events = nil,
  fetchedAt = nil,
  calendarFailed = false,
  profileFailed = false,
  eventsFailed = false,
  rateLimited = false,
  notFound = false,
}

local resolvedLogin = nil
local usernameResolved = false
local detectBusy = false
local detectAttempted = false
local cacheLoadedFor = nil
local cachePath = nil
local calendarBusy, profileBusy, eventsBusy = false, false, false
local calendarRetryAt, profileRetryAt, eventsRetryAt = 0, 0, 0

do
  if type(noctalia) == "table" and type(noctalia.pluginDataDir) == "function" then
    local ok, dir = pcall(noctalia.pluginDataDir)
    if ok and type(dir) == "string" and dir ~= "" then
      cachePath = dir .. "/github-cache.json"
    end
  end
end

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

local function getFPS()
  return clamp(toInt(view.fps, DEFAULT_FPS), 1, 30)
end

local function isAnimated()
  return view.animate ~= false
end

local function frameSeconds()
  return math.floor(frame / math.max(1, getFPS()))
end

local function nowMs()
  if type(noctalia) == "table" and type(noctalia.nowMs) == "function" then
    local ok, value = pcall(noctalia.nowMs)
    if ok and type(value) == "number" then return value end
  end
  return os.time() * 1000
end

local function nowSec()
  return nowMs() / 1000
end

local function normalizeLogin(raw)
  if type(raw) ~= "string" then return nil end
  local s = raw:gsub("^%s+", ""):gsub("%s+$", "")
  if s == "" or #s > 39 then return nil end
  if not s:match("^[%w%-]+$") then return nil end
  return s
end

-- дни с 1970-01-01 (алгоритм days_from_civil, без зависимости от TZ)
local function daysFromCivil(y, m, d)
  if m <= 2 then y = y - 1 end
  local era = math.floor(y / 400)
  local yoe = y - era * 400
  local mp = (m + 9) % 12
  local doy = math.floor((153 * mp + 2) / 5) + d - 1
  local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
  return era * 146097 + doe - 719468
end

local function parseDate(dateStr)
  if type(dateStr) ~= "string" then return nil end
  local y, m, d = dateStr:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
  if not y then return nil end
  return daysFromCivil(tonumber(y), tonumber(m), tonumber(d))
end

local function todayDay()
  local t = os.date("*t")
  return daysFromCivil(t.year, t.month, t.day)
end

local function parseUtcTimestamp(s)
  if type(s) ~= "string" then return nil end
  local y, mo, d, h, mi, se = s:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)T(%d%d):(%d%d):(%d%d)Z$")
  if not y then return nil end
  return daysFromCivil(tonumber(y), tonumber(mo), tonumber(d)) * 86400
    + tonumber(h) * 3600 + tonumber(mi) * 60 + tonumber(se)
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

local function decodeJson(raw)
  if type(noctalia) ~= "table" or type(noctalia.json) ~= "table" then return nil end
  local decoder = noctalia.json.decode
  if type(decoder) ~= "function" then return nil end
  local ok, value = pcall(decoder, raw)
  if ok and type(value) == "table" then return value end
  return nil
end

local function encodeJson(value)
  if type(noctalia) ~= "table" or type(noctalia.json) ~= "table" then return nil end
  local encoder = noctalia.json.encode
  if type(encoder) ~= "function" then return nil end
  local ok, encoded = pcall(encoder, value)
  if ok and type(encoded) == "string" then return encoded end
  return nil
end

-- кэш ----------------------------------------------------------------
local function resetData(login)
  data = {
    login = login,
    days = nil,
    yearTotal = nil,
    profile = nil,
    events = nil,
    fetchedAt = nil,
    calendarFailed = false,
    profileFailed = false,
    eventsFailed = false,
    rateLimited = false,
    notFound = false,
  }
end

local function loadCacheForLogin(login)
  if login == nil or cacheLoadedFor == login then return end
  cacheLoadedFor = login
  resetData(login)
  if cachePath == nil then return end
  if type(noctalia) ~= "table" or type(noctalia.readFile) ~= "function" then return end
  local ok, raw = pcall(noctalia.readFile, cachePath)
  if not ok or type(raw) ~= "string" or raw == "" then return end
  local obj = decodeJson(raw)
  if type(obj) ~= "table" then return end
  if type(obj.login) ~= "string" or obj.login:lower() ~= login:lower() then return end

  local days = {}
  if type(obj.days) == "table" then
    for _, item in ipairs(obj.days) do
      if type(item) == "table" and type(item.d) == "string" then
        local day = parseDate(item.d)
        if day then
          days[#days + 1] = {
            date = item.d,
            day = day,
            count = math.max(0, math.floor(tonumber(item.c) or 0)),
            level = clamp(math.floor(tonumber(item.l) or 0), 0, 4),
          }
        end
      end
    end
  end
  if #days >= 100 then
    table.sort(days, function(a, b) return a.day < b.day end)
    data.days = days
    data.yearTotal = tonumber(obj.yearTotal) or 0
  end
  if type(obj.profile) == "table" and type(obj.profile.login) == "string" then
    data.profile = {
      login = obj.profile.login,
      repos = math.max(0, math.floor(tonumber(obj.profile.repos) or 0)),
      followers = math.max(0, math.floor(tonumber(obj.profile.followers) or 0)),
    }
  end
  if type(obj.events) == "table" then
    local events = {}
    for _, item in ipairs(obj.events) do
      if type(item) == "table" and type(item.t) == "string" and type(item.r) == "string" then
        events[#events + 1] = {
          t = item.t,
          r = item.r,
          at = type(item.at) == "number" and item.at or nil,
        }
      end
    end
    data.events = events
  end
  if type(obj.fetchedAt) == "number" and obj.fetchedAt > 0 then
    data.fetchedAt = obj.fetchedAt
  end
end

local function saveCache()
  if cachePath == nil or type(noctalia) ~= "table" or type(noctalia.writeFile) ~= "function" then
    return
  end
  if type(data.days) ~= "table" and data.profile == nil and data.events == nil then return end
  local payload = {
    version = 1,
    login = data.login,
    fetchedAt = data.fetchedAt,
    yearTotal = data.yearTotal,
  }
  if type(data.days) == "table" then
    local arr = {}
    for i, d in ipairs(data.days) do
      arr[i] = { d = d.date, c = d.count, l = d.level }
    end
    payload.days = arr
  end
  if data.profile ~= nil then payload.profile = data.profile end
  if type(data.events) == "table" then
    local arr = {}
    for i, ev in ipairs(data.events) do
      arr[i] = { t = ev.t, r = ev.r, at = ev.at }
    end
    payload.events = arr
  end
  local encoded = encodeJson(payload)
  if type(encoded) == "string" then
    pcall(noctalia.writeFile, cachePath, encoded)
  end
end

-- парсеры -------------------------------------------------------------
local function parseContributions(html)
  if type(html) ~= "string" or html == "" then return nil end
  local days = {}
  local seen = {}
  local pos = 1
  local htmlLen = #html
  while pos <= htmlLen do
    local tdStart = html:find("<td", pos, true)
    if not tdStart then break end
    local tagEnd = html:find(">", tdStart, true)
    if not tagEnd then break end
    local attrs = html:sub(tdStart + 3, tagEnd - 1)
    local datePos = attrs:find('data-date="', 1, true)
    if datePos then
      local date = attrs:sub(datePos + 11, datePos + 20)
      if date:match("^%d%d%d%d%-%d%d%-%d%d$") and not seen[date] then
        local day = parseDate(date)
        if day then
          local level = 0
          local levelPos = attrs:find('data-level="', 1, true)
          if levelPos then
            level = clamp(tonumber(attrs:sub(levelPos + 12, levelPos + 12)) or 0, 0, 4)
          end

          -- сразу после </td> идёт <tool-tip for="..."> с точным числом вкладов
          local count = nil
          local closeTd = html:find("</td>", tagEnd, true)
          local nextTd = closeTd and html:find("<td", closeTd + 5, true)
          local tipStart = closeTd and html:find("<tool-tip", closeTd + 5, true)
          if tipStart and (not nextTd or tipStart < nextTd) then
            local tipTagEnd = html:find(">", tipStart, true)
            local tipClose = tipTagEnd and html:find("</tool-tip>", tipTagEnd, true)
            if tipTagEnd and tipClose then
              local tipText = html:sub(tipTagEnd + 1, tipClose - 1):gsub("^%s+", "")
              local space = tipText:find(" ", 1, true)
              if space then
                local first = tipText:sub(1, space - 1)
                if first:match("^[%d,]+$") then
                  count = tonumber((first:gsub(",", "")))
                elseif first == "No" then
                  count = 0
                end
              end
            end
          end
          if count == nil then count = level end
          seen[date] = true
          days[#days + 1] = { date = date, day = day, count = count, level = level }
        end
      end
    end
    pos = tagEnd + 1
  end
  if #days < 100 then return nil end
  table.sort(days, function(a, b) return a.day < b.day end)

  local total = nil
  local h2Pos = html:find('id="js-contribution-activity-description"', 1, true)
  if h2Pos then
    local h2End = html:find("</h2>", h2Pos, true)
    if h2End then
      local plain = html:sub(h2Pos, h2End):gsub("<[^>]->", " ")
      local num = plain:match("([%d,]+)%s+contributions?")
      if num then total = tonumber((num:gsub(",", ""))) end
    end
  end
  if total == nil then
    total = 0
    for _, d in ipairs(days) do total = total + d.count end
  end
  return days, total
end

local function parseProfile(body)
  local obj = decodeJson(body)
  if type(obj) ~= "table" or type(obj.login) ~= "string" then return nil end
  return {
    login = obj.login,
    repos = math.max(0, math.floor(tonumber(obj.public_repos) or 0)),
    followers = math.max(0, math.floor(tonumber(obj.followers) or 0)),
  }
end

local function parseEvents(body)
  local list = decodeJson(body)
  if type(list) ~= "table" then return nil end
  local out = {}
  for _, e in ipairs(list) do
    if type(e) == "table" and type(e.type) == "string" then
      local repo = "?"
      if type(e.repo) == "table" and type(e.repo.name) == "string" then
        repo = e.repo.name:match("([^/]+)$") or e.repo.name
      end
      out[#out + 1] = {
        t = e.type,
        r = repo,
        at = parseUtcTimestamp(e.created_at),
      }
      if #out >= 30 then break end
    end
  end
  table.sort(out, function(a, b)
    if a.at and b.at then return a.at > b.at end
    if a.at then return true end
    return false
  end)
  return out
end

-- статистика ----------------------------------------------------------
local function computeStats()
  if type(data.days) ~= "table" or #data.days == 0 then return nil end
  local today = todayDay()
  local byDay = {}
  local levelsByDay = {}
  local latest = nil
  for _, d in ipairs(data.days) do
    byDay[d.day] = d.count or 0
    levelsByDay[d.day] = d.level or 0
    if latest == nil or d.day > latest then latest = d.day end
  end

  local todayCount = byDay[today] or 0
  local week, month = 0, 0
  for day, c in pairs(byDay) do
    if day <= today and day >= today - 6 then week = week + c end
    if day <= today and day >= today - 29 then month = month + c end
  end

  local cursor = today
  if (byDay[cursor] or 0) == 0 then cursor = today - 1 end
  local currentStreak = 0
  while (byDay[cursor] or 0) > 0 do
    currentStreak = currentStreak + 1
    cursor = cursor - 1
  end
  if latest ~= nil and latest < today - 1 then currentStreak = 0 end

  local bestStreak, run, bestDay = 0, 0, 0
  for _, d in ipairs(data.days) do
    local c = d.count or 0
    if c > 0 then
      run = run + 1
      if run > bestStreak then bestStreak = run end
    else
      run = 0
    end
    if c > bestDay then bestDay = c end
  end

  return {
    today = today,
    todayCount = todayCount,
    week = week,
    month = month,
    year = tonumber(data.yearTotal) or 0,
    currentStreak = currentStreak,
    bestStreak = bestStreak,
    bestDay = bestDay,
    byDay = byDay,
    levelsByDay = levelsByDay,
    latestDay = latest,
  }
end

-- подписи событий -----------------------------------------------------
local function eventLabel(evType)
  if evType == "PushEvent" then return mono.tr("ev_push")
  elseif evType == "PullRequestEvent" then return mono.tr("ev_pr")
  elseif evType == "IssuesEvent" then return mono.tr("ev_issue")
  elseif evType == "PullRequestReviewEvent" then return mono.tr("ev_review")
  elseif evType == "ReleaseEvent" then return mono.tr("ev_release")
  elseif evType == "CreateEvent" then return mono.tr("ev_create")
  elseif evType == "WatchEvent" then return mono.tr("ev_star")
  elseif evType == "ForkEvent" then return mono.tr("ev_fork")
  elseif evType == "DeleteEvent" then return mono.tr("ev_delete")
  end
  return mono.tr("ev_other")
end

-- разметка ------------------------------------------------------------
local function label(props)
  props.fontFamily = props.fontFamily or view.font
  return ui.label(props)
end

local function tagText()
  if not usernameResolved then return "..." end
  if resolvedLogin == nil then return mono.tr("tag_setup") end
  if data.notFound and data.days == nil and data.profile == nil then return "404" end
  local maxChars = #mono.tr("title") > 18 and 7 or 9
  return "@" .. mono.format.fit(resolvedLogin, maxChars)
end

local function pulseFill()
  if not isAnimated() then return nil end
  local alpha = PULSE_ALPHAS[(frame % #PULSE_ALPHAS) + 1]
  if alpha >= 0.99 then return view.accent end
  return mono.withAlpha(view.accent, alpha)
end

local function eventMarker()
  if isAnimated() and frameSeconds() % 2 == 1 then return "▹" end
  return "▸"
end

local function syncedText()
  if data.fetchedAt then
    return ageShort(math.max(0, nowSec() - data.fetchedAt)) .. " " .. mono.tr("ago")
  end
  return "..."
end

local function overviewEvent()
  if type(data.events) ~= "table" or #data.events == 0 then return nil end
  local count = #data.events
  if count > 5 then count = 5 end
  local idx = 1
  if isAnimated() then
    local ticks = math.max(1, getFPS() * TICKER_SECONDS)
    idx = (math.floor(frame / ticks) % count) + 1
  end
  return data.events[idx]
end

local function header()
  local fill = pulseFill()
  if fill ~= nil then
    return mono.header(view, mono.tr("title"), tagText(), { fill = fill })
  end
  return mono.header(view, mono.tr("title"), tagText())
end

local function card(children)
  return mono.card(view, children)
end

local function metricRow(name, value, nameColor)
  return mono.metricRow(view, name, value, nameColor)
end

local function compactRow(name, value, nameColor)
  local text = mono.format.fit(value, 24)
  return ui.row({ width = CONTENT_W, gap = 4, align = "center", justify = "space_between" }, {
    label({ text = name, fontSize = 11, fontWeight = "bold", color = nameColor }),
    label({ text = text, fontSize = 11, color = "on_surface" }),
  })
end

local function footerLine(text, color, bold)
  local props = {
    text = mono.format.fit(text, 38),
    fontSize = 10,
    color = color or "on_surface_variant",
  }
  if bold then props.fontWeight = "bold" end
  return label(props)
end

local function heatmapColumn(stats)
  local weeks = clamp(toInt(view.graph_weeks, 16), 8, 26)
  local gap = 2
  local cellW = math.floor((CONTENT_W - gap * (weeks - 1)) / weeks)
  if cellW > 12 then cellW = 12 end
  if cellW < 4 then
    gap = 1
    cellW = math.floor((CONTENT_W - gap * (weeks - 1)) / weeks)
  end
  if cellW < 2 then cellW = 2 end
  local cellH = 7
  local animated = isAnimated()
  local waveOffset = frame % weeks

  local baseAlpha = { [0] = 0, [1] = 0.30, [2] = 0.55, [3] = 0.78, [4] = 1.0 }
  local fills, waveFills = {}, {}
  for lvl = 0, 4 do
    if lvl == 0 then
      fills[0] = "outline_variant/0.25"
      waveFills[0] = fills[0]
    else
      local a = baseAlpha[lvl]
      fills[lvl] = a >= 0.99 and view.accent or mono.withAlpha(view.accent, a)
      local boosted = math.min(1, a + 0.22)
      waveFills[lvl] = boosted >= 0.99 and view.accent or mono.withAlpha(view.accent, boosted)
    end
  end

  local today = stats.today
  local currentWeekStart = today - ((today + 4) % 7)
  local start = currentWeekStart - (weeks - 1) * 7

  local rows = {}
  for row = 0, 6 do
    local boxes = {}
    for col = 0, weeks - 1 do
      local dayNum = start + col * 7 + row
      local level = 0
      if dayNum <= today and stats.levelsByDay[dayNum] ~= nil then
        level = clamp(stats.levelsByDay[dayNum], 0, 4)
      end
      local boosted = animated and ((col + row) % weeks == waveOffset)
      boxes[col + 1] = ui.box({
        width = cellW,
        height = cellH,
        radius = 2,
        fill = boosted and waveFills[level] or fills[level],
      })
    end
    rows[row + 1] = ui.row({
      width = CONTENT_W,
      gap = gap,
      align = "center",
      justify = "center",
    }, boxes)
  end
  return ui.column({ width = CONTENT_W, gap = gap, align = "center" }, rows)
end

local function renderSetup()
  desktopWidget.render(card({
    header(),
    label({ text = mono.tr("setup_title"), fontSize = 13, fontWeight = "bold", color = "on_surface" }),
    footerLine(mono.tr("setup_hint")),
  }))
end

local function renderLoading()
  local dots = "..."
  if isAnimated() then
    dots = string.rep(".", (frameSeconds() % 3) + 1)
  end
  desktopWidget.render(card({
    header(),
    label({ text = mono.tr("syncing") .. " " .. dots, fontSize = 12, fontWeight = "bold", color = "on_surface_variant" }),
  }))
end

local function renderNotFound()
  desktopWidget.render(card({
    header(),
    label({ text = mono.tr("user_not_found"), fontSize = 12, fontWeight = "bold", color = "on_surface" }),
    footerLine("@" .. (resolvedLogin or "")),
  }))
end

local function renderNoData()
  local message = data.rateLimited and mono.tr("rate_limited") or mono.tr("offline")
  desktopWidget.render(card({
    header(),
    label({ text = mono.tr("no_data"), fontSize = 13, fontWeight = "bold", color = "on_surface" }),
    footerLine(message, view.accent, true),
  }))
end

local function hasActiveFailure()
  if data.calendarFailed then return true end
  if view.show_profile and data.profileFailed then return true end
  if view.show_events and data.eventsFailed then return true end
  return false
end

local function overviewChildren(stats)
  local children = { header() }

  if stats ~= nil then
    table.insert(children, metricRow(
      mono.tr("contrib_label"),
      string.format("%d %s · %d %s", stats.todayCount, mono.tr("today_word"), stats.week, mono.tr("this_week_word")),
      "on_surface_variant"))
    table.insert(children, metricRow(
      mono.tr("streak_label"),
      string.format("%dd %s · %dd %s", stats.currentStreak, mono.tr("now_word"), stats.bestStreak, mono.tr("best_word")),
      "on_surface_variant"))
    if view.show_graph then
      table.insert(children, heatmapColumn(stats))
    end
  else
    local missing = data.calendarFailed and "N/A" or "..."
    table.insert(children, metricRow(mono.tr("contrib_label"), missing, "on_surface_variant"))
    table.insert(children, metricRow(mono.tr("streak_label"), missing, "on_surface_variant"))
  end

  if view.show_profile and type(data.profile) == "table" then
    local parts = {}
    if stats ~= nil then
      parts[#parts + 1] = string.format("%s %d", mono.tr("year_label"), stats.year)
    end
    parts[#parts + 1] = string.format("%d %s", data.profile.repos, mono.tr("repos_unit"))
    parts[#parts + 1] = string.format("%d %s", data.profile.followers, mono.tr("followers_unit"))
    table.insert(children, footerLine(table.concat(parts, " · ")))
  elseif stats ~= nil then
    table.insert(children, footerLine(string.format("%s %d", mono.tr("year_label"), stats.year)))
  end

  if view.show_events then
    local ev = overviewEvent()
    if ev ~= nil then
      local evName = ev.t == "PushEvent" and mono.tr("pushed_label") or eventLabel(ev.t)
      local age = ev.at and ageShort(math.max(0, nowSec() - ev.at)) or "?"
      table.insert(children, footerLine(string.format(
        "%s %s %s · %s %s",
        eventMarker(), evName, mono.format.fit(ev.r, 20), age, mono.tr("ago"))))
    end
  end

  table.insert(children, footerLine(string.format("%s %s", mono.tr("synced_label"), syncedText())))

  if data.rateLimited then
    table.insert(children, footerLine(mono.tr("rate_limited"), view.accent, true))
  elseif hasActiveFailure()
    and (stats ~= nil or (view.show_profile and data.profile ~= nil) or (view.show_events and type(data.events) == "table")) then
    table.insert(children, footerLine(mono.tr("stale_label"), view.accent, true))
  end

  return children
end

local function detailChildren(stats)
  local children = { header() }

  if stats ~= nil then
    table.insert(children, compactRow(
      "> " .. mono.tr("today_label"),
      string.format("%d %s", stats.todayCount, mono.tr("contrib_unit")),
      view.accent))
    table.insert(children, compactRow(
      "  " .. mono.tr("week_label"),
      string.format("%d %s", stats.week, mono.tr("contrib_unit")),
      "on_surface_variant"))
    table.insert(children, compactRow(
      "  " .. mono.tr("month_label"),
      string.format("%d %s · %s %d", stats.month, mono.tr("contrib_unit"), mono.tr("best_word"), stats.bestDay),
      "on_surface_variant"))
    table.insert(children, compactRow(
      "  " .. mono.tr("year_label"),
      string.format("%d %s", stats.year, mono.tr("contrib_unit")),
      "on_surface_variant"))
    table.insert(children, compactRow(
      "  " .. mono.tr("streak_label"),
      string.format("%dd %s · %dd %s", stats.currentStreak, mono.tr("now_word"), stats.bestStreak, mono.tr("best_word")),
      "on_surface_variant"))
  else
    local missing = data.calendarFailed and "N/A" or "..."
    table.insert(children, compactRow("> " .. mono.tr("today_label"), missing, view.accent))
  end

  if view.show_profile and type(data.profile) == "table" then
    table.insert(children, compactRow(
      "  " .. mono.tr("profile_label"),
      string.format("%d %s · %d %s", data.profile.repos, mono.tr("repos_unit"), data.profile.followers, mono.tr("followers_unit")),
      "on_surface_variant"))
  end

  if view.show_events then
    table.insert(children, label({
      text = mono.tr("activity_label"),
      fontSize = 10,
      fontWeight = "bold",
      color = "on_surface_variant",
    }))
    if type(data.events) == "table" then
      if #data.events == 0 then
        table.insert(children, label({
          text = "  " .. mono.tr("no_events"),
          fontSize = 11,
          color = "on_surface_variant",
        }))
      else
        local shown = 0
        local marker = eventMarker()
        for i = 1, #data.events do
          if shown >= 3 then break end
          local ev = data.events[i]
          local age = ev.at and ageShort(math.max(0, nowSec() - ev.at)) or "?"
          local left = (shown == 0 and (marker .. " ") or "  ") .. eventLabel(ev.t)
          local right = string.format("%s · %s", mono.format.fit(ev.r, 18), age)
          table.insert(children, compactRow(left, right, shown == 0 and view.accent or "on_surface_variant"))
          shown = shown + 1
        end
      end
    else
      table.insert(children, compactRow(
        "  " .. (data.eventsFailed and "N/A" or "..."),
        "",
        "on_surface_variant"))
    end
  end

  table.insert(children, compactRow("  " .. mono.tr("synced_label"), syncedText(), "on_surface_variant"))

  return children
end

local function render()
  if not usernameResolved then
    renderLoading()
    return
  end
  if resolvedLogin == nil then
    renderSetup()
    return
  end
  loadCacheForLogin(resolvedLogin)
  local stats = computeStats()
  local hasData = stats ~= nil or data.profile ~= nil or data.events ~= nil
  if data.notFound and not hasData then
    renderNotFound()
    return
  end
  if not hasData then
    if calendarBusy or profileBusy or eventsBusy then
      renderLoading()
    else
      renderNoData()
    end
    return
  end
  if mode == 1 then
    desktopWidget.render(card(detailChildren(stats)))
  else
    desktopWidget.render(card(overviewChildren(stats)))
  end
end

-- сеть ----------------------------------------------------------------
local function curlArgv(url, accept)
  return {
    "curl", "-fsSL",
    "--max-time", "10",
    "-A", USER_AGENT,
    "-H", accept,
    "-w", "\n%{http_code}",
    url,
  }
end

local function parseCurlResult(res)
  if type(res) ~= "table" then return nil, nil, false end
  local stdout = type(res.stdout) == "string" and res.stdout or ""
  local body, code = stdout:match("^(.*)\n(%d%d%d)%s*$")
  local status = tonumber(code)
  if res.exitCode == 0 and not res.timedOut and body ~= nil and status ~= nil
    and status >= 200 and status < 300 then
    return body, status, false
  end
  return nil, status, status == 403 or status == 429
end

local function startCurl(url, accept, callback)
  if type(noctalia) ~= "table" or type(noctalia.runAsync) ~= "function" then
    return false
  end
  local argv = curlArgv(url, accept)
  local okCall, accepted = pcall(noctalia.runAsync, argv, function(res)
    local body, status, rateLimited = parseCurlResult(res)
    callback(body, status, rateLimited)
  end, FETCH_TIMEOUT_MS)
  if okCall and accepted then return true end
  return false
end

local function afterFailure(kind, status, rateLimited)
  local retryMs = rateLimited and RATE_RETRY_MS or FAIL_RETRY_MS
  local untilMs = nowMs() + retryMs
  if kind == "calendar" then
    data.calendarFailed = true
    calendarRetryAt = untilMs
  elseif kind == "profile" then
    data.profileFailed = true
    profileRetryAt = untilMs
  else
    data.eventsFailed = true
    eventsRetryAt = untilMs
  end
  if rateLimited then data.rateLimited = true end
  if status == 404 then data.notFound = true end
end

local function refreshCalendar(login)
  if calendarBusy then return end
  local nowMsVal = nowMs()
  if calendarRetryAt > nowMsVal then return end
  calendarBusy = true
  local url = string.format(HTML_CONTRIB_FMT, login)
  local started = startCurl(url, ACCEPT_HTML, function(body, status, rateLimited)
    calendarBusy = false
    if resolvedLogin == nil or resolvedLogin:lower() ~= login:lower() then return end
    if body ~= nil then
      local days, total = parseContributions(body)
      if days ~= nil then
        data.days = days
        data.yearTotal = total
        data.calendarFailed = false
        data.notFound = false
        data.fetchedAt = nowSec()
        calendarRetryAt = 0
        saveCache()
      else
        afterFailure("calendar", status, rateLimited)
      end
    else
      afterFailure("calendar", status, rateLimited)
    end
    render()
  end)
  if not started then
    calendarBusy = false
    afterFailure("calendar", nil, false)
    render()
  end
end

local function refreshProfile(login)
  if profileBusy then return end
  local nowMsVal = nowMs()
  if profileRetryAt > nowMsVal then return end
  profileBusy = true
  local url = string.format(API_USER_FMT, login)
  local started = startCurl(url, ACCEPT_JSON, function(body, status, rateLimited)
    profileBusy = false
    if resolvedLogin == nil or resolvedLogin:lower() ~= login:lower() then return end
    local profile = body and parseProfile(body) or nil
    if profile ~= nil then
      data.profile = profile
      data.profileFailed = false
      data.rateLimited = false
      data.notFound = false
      data.fetchedAt = nowSec()
      profileRetryAt = 0
      saveCache()
    else
      afterFailure("profile", status, rateLimited)
    end
    render()
  end)
  if not started then
    profileBusy = false
    afterFailure("profile", nil, false)
    render()
  end
end

local function refreshEvents(login)
  if eventsBusy then return end
  local nowMsVal = nowMs()
  if eventsRetryAt > nowMsVal then return end
  eventsBusy = true
  local url = string.format(API_EVENTS_FMT, login)
  local started = startCurl(url, ACCEPT_JSON, function(body, status, rateLimited)
    eventsBusy = false
    if resolvedLogin == nil or resolvedLogin:lower() ~= login:lower() then return end
    local events = body and parseEvents(body) or nil
    if events ~= nil then
      data.events = events
      data.eventsFailed = false
      data.rateLimited = false
      data.notFound = false
      data.fetchedAt = nowSec()
      eventsRetryAt = 0
      saveCache()
    else
      afterFailure("events", status, rateLimited)
    end
    render()
  end)
  if not started then
    eventsBusy = false
    afterFailure("events", nil, false)
    render()
  end
end

local function refreshAll()
  if not usernameResolved or resolvedLogin == nil then return end
  loadCacheForLogin(resolvedLogin)
  refreshCalendar(resolvedLogin)
  if view.show_profile then refreshProfile(resolvedLogin) end
  if view.show_events then refreshEvents(resolvedLogin) end
end

local function ensureUsername()
  if usernameResolved or detectBusy then return end
  local explicit = normalizeLogin(view.username)
  if explicit ~= nil then
    resolvedLogin = explicit
    usernameResolved = true
    loadCacheForLogin(resolvedLogin)
    return
  end
  if detectAttempted then return end
  detectAttempted = true
  if type(noctalia) ~= "table" or type(noctalia.runAsync) ~= "function" then
    usernameResolved = true
    return
  end
  detectBusy = true
  local okCall, accepted = pcall(noctalia.runAsync, { "git", "config", "--global", "github.user" }, function(res)
    detectBusy = false
    usernameResolved = true
    if type(res) == "table" and res.exitCode == 0 and not res.timedOut then
      resolvedLogin = normalizeLogin(res.stdout)
    end
    if resolvedLogin ~= nil then
      loadCacheForLogin(resolvedLogin)
      refreshAll()
    end
    render()
  end, 3000)
  if not okCall or not accepted then
    detectBusy = false
    usernameResolved = true
    render()
  end
end

function onFrameTick(deltaMs)
  if not isAnimated() then return end
  local dt = tonumber(deltaMs) or 0
  if dt > MAX_DT_MS then dt = MAX_DT_MS end
  frameTimer = frameTimer + dt
  local frameMs = 1000 / getFPS()
  local steps = math.floor(frameTimer / frameMs)
  if steps <= 0 then return end
  frameTimer = frameTimer - steps * frameMs
  frame = frame + steps
  render()
end

function onCardClick()
  mode = 1 - mode
  render()
end

function update()
  local updateMs = clamp(toInt(view.update_ms, 180000), UPDATE_MIN_MS, UPDATE_MAX_MS)
  noctalia.setUpdateInterval(updateMs)
  if isAnimated() then
    desktopWidget.setNeedsFrameTick(true)
  end
  ensureUsername()
  if usernameResolved and resolvedLogin ~= nil then
    loadCacheForLogin(resolvedLogin)
    refreshAll()
  end
  render()
end

update()
