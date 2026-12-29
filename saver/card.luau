--!nonstrict
-- maximrock/saver:card — large desktop widget card with the same night board
-- (block clock, DAY/HOUR rulers, animated night-tide tail, footer).

local mono = require("./lib/mono_ascii.luau")
local render = require("./render.luau")

local view = mono.widget("saver")
local GENERATION_REFRESH_MS = 60000

local generation = nil
local generationBusy = false
local generationCheckedAt = nil

local function nowMs()
  if type(noctalia) == "table" and type(noctalia.nowMs) == "function" then
    local ok, ms = pcall(noctalia.nowMs)
    if ok and type(ms) == "number" then return ms end
  end
  return os.time() * 1000
end

local function refreshGeneration(ms)
  if generationBusy then return end
  if generationCheckedAt ~= nil and ms - generationCheckedAt < GENERATION_REFRESH_MS then return end
  generationBusy = true
  generationCheckedAt = ms
  render.fetchGeneration(function(gen)
    generationBusy = false
    if gen ~= nil then generation = gen end
  end)
end

local function draw()
  desktopWidget.render(render.tree(view, "card", {
    time = render.nowTable(),
    width = view.width,
    stats = render.readStats(),
    uptime = render.readUptime(),
    generation = generation,
  }))
end

function onCardClick()
  -- Informational card: no click action.
end

function update()
  if type(desktopWidget.setWantsSecondTicks) == "function" then
    desktopWidget.setWantsSecondTicks(true)
  else
    noctalia.setUpdateInterval(1000)
  end
  refreshGeneration(nowMs())
  draw()
end

update()
