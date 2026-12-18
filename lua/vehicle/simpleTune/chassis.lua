-- SimpleTune (vehicle side): everything around the wheels except the tires.
-- Settings: see simpleTune/chassisTuner.lua on the GE side.
-- getInfo returns {front, rear, brakeForce, brakeBias, handbrake}.

return require("simpleTune/moduleRunner").new({
  suspension = require("simpleTune/suspension"),
  brakes = require("simpleTune/brakes")
})
