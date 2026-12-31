--!nonstrict
-- maximrock/rain:screen — fullscreen classic matrix rain with a heavy-font
-- clock assembled from falling glyph cells (symbols pass through the clock
-- and stay locked in its mask). Frame-driven at fps while animate is on.

local mono = require("./lib/mono_ascii.luau")
local render = require("./render.luau")

local view = mono.widget("rain")
local MAX_DT_MS = 1000

local animTime = 0
local frameTimer = 0
local clock = {}

local function fps()
  local n = math.floor(tonumber(view.fps) or 6)
  if n < 1 then n = 1 end
  if n > 30 then n = 30 end
  return n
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

-- Clicking anywhere (or pressing a key in the hidden focused input) closes
-- the saver; the idle service then resumes normal inactivity tracking.
function onScreenDismiss()
  noctalia.layer.hide("screen")
end

local function draw()
  local now = render.nowTable()
  local w, h = outputSize()
  layer.render(render.screenTree(view, {
    width = w,
    height = h,
    now = now,
    animTime = animTime,
    animate = view.animate ~= false,
    clock = clock,
  }))
end

function onFrameTick(deltaMs)
  if view.animate == false then return end
  local dt = tonumber(deltaMs) or 0
  if dt > MAX_DT_MS then dt = MAX_DT_MS end
  frameTimer = frameTimer + dt
  local frameMs = 1000 / fps()
  local steps = math.floor(frameTimer / frameMs)
  if steps <= 0 then return end
  frameTimer = frameTimer - steps * frameMs
  animTime = animTime + steps * frameMs / 1000
  draw()
end

function update()
  if view.animate == false then
    draw()
  end
end

if view.animate ~= false then
  layer.setNeedsFrameTick(true)
else
  noctalia.setUpdateInterval(1000)
end

draw()
