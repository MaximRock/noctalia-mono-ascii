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

noctalia.layer.hide("screen")

if timeoutMin > 0 then
  noctalia.idle.watch(timeoutMin * 60, function(idle)
    if idle then
      noctalia.layer.show("screen")
    else
      noctalia.layer.hide("screen")
    end
  end)
end

function onExit()
  noctalia.layer.hide("screen")
end
