-- SimpleTune: tells whether a car has the code that a part of another car asks for. A car only
-- finds the code of its own vehicle folder and what is shared by all cars.

local M = {}

-- name: as the game's jbeam files give it, without the folder "lua" and without ".lua".
-- model: the car's vehicle folder.
function M.exists(name, model)
  if type(name) ~= "string" then return false end
  return FS:fileExists("lua/vehicle/" .. name .. ".lua")
    or type(model) == "string" and FS:fileExists("/vehicles/" .. model .. "/lua/" .. name .. ".lua")
end

return M
