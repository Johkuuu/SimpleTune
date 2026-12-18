-- SimpleTune: finds the part for one axle that matches the part on another.
-- Responsibility: when a differential or final drive gets drive again, pick the
-- option that is closest to the one the car already has on the other axle. No part is changed here.

local M = {}

local jbeamIO = require("jbeam/io")

-- Words that only say which axle a part is for.
local axleWords = {"front", "rear", "_f", "_r"}

-- A part name without its axle, so that front and rear versions compare equal.
local function withoutAxle(partName)
  local name = partName:lower() .. "_"
  for _, word in ipairs(axleWords) do
    name = name:gsub(word:gsub("%p", "%%%0") .. "([_%d])", "%1")
  end
  return name
end

-- "open", "lsd", "locked" and so on. Nil if the part has no differential.
local function getDiffType(ioCtx, partName)
  local part = jbeamIO.getPart(ioCtx, partName) or {}
  for _, row in ipairs(type(part.powertrain) == "table" and part.powertrain or {}) do
    if type(row) == "table" and row[1] == "differential" and type(row[5]) == "table" then return row[5].diffType end
  end
end

-- The usable option with the same name apart from the axle, nil if there is none.
-- Takes the same arguments as find, but has no use for the first one.
function M.findSame(_, options, modelPartName, isUsable)
  local wantedName = withoutAxle(modelPartName)
  for _, option in ipairs(options) do
    if option.part ~= "" and withoutAxle(option.part) == wantedName and isUsable(option) then return option end
  end
end

-- options: the choices of the slot to fill. isUsable(option) says whether an option
-- would get drive. Returns the option to fit, nil if none is usable.
function M.find(ioCtx, options, modelPartName, isUsable)
  local usable = {}
  for _, option in ipairs(options) do
    if option.part ~= "" and isUsable(option) then table.insert(usable, option) end
  end
  local wantedName, wantedType = withoutAxle(modelPartName), getDiffType(ioCtx, modelPartName)
  for _, option in ipairs(usable) do
    if withoutAxle(option.part) == wantedName then return option end
  end
  for _, option in ipairs(usable) do
    if wantedType and getDiffType(ioCtx, option.part) == wantedType then return option end
  end
  return usable[1]
end

return M
