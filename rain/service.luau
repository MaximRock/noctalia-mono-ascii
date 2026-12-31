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
local manual = false

noctalia.layer.hide("screen")

if timeoutMin > 0 then
  noctalia.idle.watch(timeoutMin * 60, function(idle)
    if manual then return end
    if idle then
      noctalia.layer.show("screen")
    else
      noctalia.layer.hide("screen")
    end
  end)
end

function onExit()
  manual = false
  noctalia.layer.hide("screen")
end

-- Manual preview from the shell (works even when timeout_min = 0 or while
-- waiting for idle):
--   noctalia msg plugin maximrock/rain:watch all show
--   noctalia msg plugin maximrock/rain:watch all hide
function onIpc(event, payload)
  if event == "show" then
    manual = true
    noctalia.layer.show("screen")
  elseif event == "hide" then
    manual = false
    noctalia.layer.hide("screen")
  end
end
