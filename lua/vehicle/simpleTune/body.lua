-- SimpleTune (vehicle side): weight and aerodynamics.
-- Settings: see simpleTune/bodyTuner.lua on the GE side.
-- getInfo returns {weight, aero}, see weight.lua and aero.lua.

return require("simpleTune/moduleRunner").new({
  weight = require("simpleTune/weight"),
  aero = require("simpleTune/aero")
})
