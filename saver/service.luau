--!nonstrict
-- maximrock/saver:watch — следит за простоем и показывает/скрывает
-- полноэкранный слой maximrock/saver:board. Настройки — lib/config.luau (saver).

local mono = require("./lib/mono_ascii.luau")
local view = mono.widget("saver")

local function clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

local timeoutMin = clamp(tonumber(view.timeout_min) or 10, 1, 240)
local timeoutSec = timeoutMin * 60

-- Слой ленивый: скрываем на случай перезапуска/перезагрузки настроек.
noctalia.layer.hide("board")

noctalia.idle.watch(timeoutSec, function(idle)
  if idle then
    noctalia.layer.show("board")
  else
    noctalia.layer.hide("board")
  end
end)

function onExit()
  noctalia.layer.hide("board")
end
