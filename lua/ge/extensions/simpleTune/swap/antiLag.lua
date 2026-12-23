-- SimpleTune: takes the car's anti-lag out if its engine has no turbo any more. The game's
-- controller for it raises an error in every frame it works without one, which stops the rest
-- of the car, so it can't stay.

local M = {}

local fileName = "powertrainControl/antiLag"

-- vehicle: with everything fitted, as a kit can bring a turbo back.
function M.removeWithoutTurbo(vehicle)
  local turbo = vehicle.mainEngine.turbocharger
  if turbo and vehicle[turbo] or type(vehicle.controller) ~= "table" then return end
  for key, controller in pairs(vehicle.controller) do
    if type(controller) == "table" and controller.fileName == fileName then vehicle.controller[key] = nil end
  end
end

return M
