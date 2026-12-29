--!nonstrict
-- maximrock/saver:board — fullscreen layer entry: renders the night board
-- on all outputs, scaled to each output's height/width and redrawn when the
-- second changes (no frame tick; update interval only polls for the boundary).

local mono = require("./lib/mono_ascii.luau")
local render = require("./render.luau")

local view = mono.widget("saver")
local GENERATION_REFRESH_MS = 60000

local generation = nil
local generationBusy = false
local generationCheckedAt = nil
local lastSecond = nil
local dirty = true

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
    if gen ~= nil and gen ~= generation then
      generation = gen
      dirty = true
    end
  end)
end

local function outputSize()
  local name = layer.outputName()
  if type(noctalia) == "table" and type(noctalia.outputs) == "function" then
    local ok, outs = pcall(noctalia.outputs)
    if ok and type(outs) == "table" then
      for _, out in ipairs(outs) do
        if type(out) == "table" and out.name == name then
          return tonumber(out.width) or 1920, tonumber(out.height) or 1080
        end
      end
    end
  end
  return 1920, 1080
end

local function draw()
  local w, h = outputSize()
  layer.render(render.tree(view, "screen", {
    time = render.nowTable(),
    width = w,
    height = h,
    stats = render.readStats(),
    uptime = render.readUptime(),
    generation = generation,
  }))
end

function update()
  local ms = nowMs()
  local sec = math.floor(ms / 1000)
  refreshGeneration(ms)
  if sec ~= lastSecond or dirty then
    lastSecond = sec
    dirty = false
    draw()
  end
end

noctalia.setUpdateInterval(250)
refreshGeneration(nowMs())
draw()
