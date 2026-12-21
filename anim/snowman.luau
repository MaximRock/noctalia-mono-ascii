--!nonstrict
-- maximrock/anim:snowman — animated snowman desktop widget.
-- Original ASCII art; animation inspired by zen-dix/mono-ascii (MIT).
-- 12 frames, default 4 FPS (3-second loop): 5-row snowman exactly per sketch
-- (hat _===_, face (-.0), arms/body \( * )/, body ( * ), base (_____)),
-- accent carrot/arms/buttons, wink (-.^) on frames 5-6, waving style waves
-- its right arm, tight rows, snow spans the card width and falls
-- top-to-bottom (one row every 3 frames).

local mono = require("./lib/mono_ascii.luau")
local frames = require("./frames.luau")

local view = mono.widget("anim")
local DEFAULT_FPS = 4
local FRAME_COUNT = frames.frame_count or 12
local SNOW_EVERY = 3

local frame = 1
local frameTimer = 0
local snowTick = 0
local snowCounter = 0

local function header(tag)
  return mono.header(view, "ANIM // " .. mono.tr("snowman_tag"), tag)
end

local function card(children)
  return mono.card(view, children)
end

local function getStyle()
  local style = view.snowman_style or "chill"
  if style ~= "chill" and style ~= "waving" and style ~= "blizzard" then
    style = "chill"
  end
  return style
end

local function clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

local function getFPS()
  local fps = tonumber(view.fps) or DEFAULT_FPS
  return clamp(fps, 1, 30)
end

local function render()
  local style = getStyle()
  local rows = frames.snowman.frame(style, frame - 1, snowTick, view.snow ~= false, view.width)
  local children = {}
  if view.show_header ~= false then
    table.insert(children, header(mono.tr(style):upper()))
  end

  local contentW = view.width - 28
  table.insert(children, mono.artBlock(view, rows, contentW))

  desktopWidget.render(card(children))
end

local function onCardClick()
  -- Cycle snowman style
  local styles = { "chill", "waving", "blizzard" }
  local current = getStyle()
  local idx = 1
  for i, s in ipairs(styles) do
    if s == current then idx = i break end
  end
  view.snowman_style = styles[(idx % #styles) + 1]
  render()
end

-- One host frame tick can span a long gap (the widget surface stops getting
-- frame callbacks while it is hidden, e.g. on another workspace), so advance
-- every elapsed art frame at once and keep only the remainder. Draining the
-- backlog one frame per display tick played the loop at display refresh rate
-- for minutes ("very fast" blinking after every workspace switch).
local MAX_DT_MS = 1000

function onFrameTick(deltaMs)
  if not (view.animate == true or view.animate == nil) then return end
  local dt = tonumber(deltaMs) or 0
  if dt > MAX_DT_MS then dt = MAX_DT_MS end
  frameTimer = frameTimer + dt
  local frameMs = 1000 / getFPS()
  local steps = math.floor(frameTimer / frameMs)
  if steps <= 0 then return end
  frameTimer = frameTimer - steps * frameMs
  frame = ((frame - 1 + steps) % FRAME_COUNT) + 1
  snowCounter = snowCounter + steps
  local snowSteps = math.floor(snowCounter / SNOW_EVERY)
  if snowSteps > 0 then
    snowCounter = snowCounter % SNOW_EVERY
    snowTick = snowTick + snowSteps
  end
  render()
end

function update()
  noctalia.setUpdateInterval(1000) -- config reload check
  if view.animate ~= false then
    desktopWidget.setNeedsFrameTick(true)
  end
  render()
end

update()
