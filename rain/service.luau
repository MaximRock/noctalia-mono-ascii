--!nonstrict
-- maximrock/rain:watch — следит за простоем и показывает/скрывает
-- полноэкранный дождь maximrock/rain:screen. timeout_min = 0 отключает заставку.

local mono = require("./lib/mono_ascii.luau")
local view = mono.widget("rain")

local function clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

local timeoutMin = clamp(tonumber(view.timeout_min) or 10, 0, 240)
local quietUntil = 0

local function nowMs()
  if type(noctalia) == "table" and type(noctalia.nowMs) == "function" then
    local ok, value = pcall(noctalia.nowMs)
    if ok and type(value) == "number" then return value end
  end
  return os.time() * 1000
end

noctalia.layer.hide("screen")

if timeoutMin > 0 then
  noctalia.idle.watch(timeoutMin * 60, function(idle)
    if idle then
      noctalia.layer.show("screen")
    elseif nowMs() >= quietUntil then
      noctalia.layer.hide("screen")
    end
  end)
end

function onExit()
  quietUntil = 0
  noctalia.layer.hide("screen")
end

-- Manual preview from the shell (works even when timeout_min = 0 or while
-- waiting for idle):
--   noctalia msg plugin maximrock/rain:watch all show
--   noctalia msg plugin maximrock/rain:watch all hide
-- The short quiet window keeps the Enter of the `show` command from hiding
-- the layer immediately; after it, idle/input handling works normally.
function onIpc(event, payload)
  if event == "show" then
    quietUntil = nowMs() + 1200
    noctalia.layer.show("screen")
  elseif event == "hide" then
    quietUntil = 0
    noctalia.layer.hide("screen")
  end
end
