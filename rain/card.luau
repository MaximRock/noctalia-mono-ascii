--!nonstrict
-- maximrock/rain:card — desktop widget with pure symbol rain (no clock).

local mono = require("./lib/mono_ascii.luau")
local render = require("./render.luau")

local view = mono.widget("rain")
local MAX_DT_MS = 1000

local animTime = 0
local frameTimer = 0

local function fps()
  local n = math.floor(tonumber(view.fps) or 6)
  if n < 1 then n = 1 end
  if n > 30 then n = 30 end
  return n
end

local function draw()
  desktopWidget.render(render.cardTree(view, { animTime = animTime }))
end

function onCardClick()
  -- decorative card: no click action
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
  noctalia.setUpdateInterval(1000)
  if view.animate ~= false then
    desktopWidget.setNeedsFrameTick(true)
  end
  draw()
end

update()
