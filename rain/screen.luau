--!nonstrict
-- maximrock/rain:screen — fullscreen classic matrix rain with a 7x9 glyph-mosaic
-- clock assembled by falling streams in the bottom-right corner. Frame-driven
-- at fps while animate is on.

local mono = require("./lib/mono_ascii.luau")
local render = require("./render.luau")

local view = mono.widget("rain")
local MAX_DT_MS = 1000

local animTime = 0
local frameTimer = 0
local initialized = false
local clockText = nil
local clockDigits = nil
local slotStart = { nil, nil, nil, nil }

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

local function refreshClock()
  local now = render.nowTable()
  local text = render.clockText(now)
  local digits = render.clockDigits(text)
  local animate = view.animate ~= false
  if not initialized then
    initialized = true
    clockText = text
    clockDigits = digits
    if animate then
      slotStart = { animTime, animTime, animTime, animTime }
    else
      slotStart = { nil, nil, nil, nil }
    end
  elseif text ~= clockText then
    for i = 1, 4 do
      if digits[i] ~= clockDigits[i] then
        if animate then slotStart[i] = animTime else slotStart[i] = nil end
        clockDigits[i] = digits[i]
      end
    end
    clockText = text
  end
  local colonDim = animate and (tonumber(now.sec) or 0) % 2 == 1
  return now, colonDim
end

local function draw()
  local now, colonDim = refreshClock()
  local w, h = outputSize()
  layer.render(render.screenTree(view, {
    width = w,
    height = h,
    now = now,
    animTime = animTime,
    clockText = clockText,
    clockDigits = clockDigits,
    slotStart = slotStart,
    colonDim = colonDim,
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
