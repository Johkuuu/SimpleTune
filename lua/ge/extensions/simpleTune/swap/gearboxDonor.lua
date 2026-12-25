-- SimpleTune: builds a donor gearbox the way the game would build it in its own car, with
-- its default clutch or torque converter. See donorResolver.lua for how that is done.

local M = {}

local tableSchema = require("jbeam/tableSchema")
local donorResolver = require("simpleTune/swap/donorResolver")
local gearboxChain = require("simpleTune/swap/gearboxChain")
local vehicleCode = require("simpleTune/swap/vehicleCode")

local sectionNames = {"gearbox", "clutch", "torqueConverter", "vehicleController"}
local modeKeys = {"automaticModes", "defaultAutomaticMode", "defaultAutomaticForwardMode", "defaultForwardMode", "hShifterModePositions"}

-- Shafts and differentials belong to the donor's own car. Without their rows the variables
-- they use are not asked for either. The first row is the header.
local function keepGearboxRows(part)
  local rows = part.powertrain
  if type(rows) ~= "table" then return end
  local kept = {rows[1]}
  for i = 2, #rows do
    local row = rows[i]
    if type(row) == "table" and (gearboxChain.isGearbox(row[1]) or gearboxChain.isCoupling(row[1])) then table.insert(kept, row) end
  end
  part.powertrain = kept
end

local function keepGearboxSections(parts)
  local wanted = {powertrain = true}
  for _, name in ipairs(sectionNames) do wanted[name] = true end
  donorResolver.keepSections(parts, wanted)
  for _, part in ipairs(parts) do keepGearboxRows(part) end
end

local function isFinite(value)
  return type(value) == "number" and value == value and math.abs(value) ~= math.huge
end

-- The gears from the lowest reverse gear up, with a 0 for neutral between reverse and first.
-- One that is missing or wrong would stop the car's own code in the middle of its start. The 0 is
-- not optional either: the game takes whatever comes first after the reverse gears for neutral, so
-- without it the car would drive off in neutral and lack its first gear.
local function checkRatios(gearbox, deviceType)
  local ratios = gearbox.gearRatios
  if deviceType == "cvtGearbox" and ratios == nil then
    for _, key in ipairs({"minGearRatio", "maxGearRatio"}) do
      if gearbox[key] ~= nil and not (isFinite(gearbox[key]) and gearbox[key] > 0) then error("its " .. key .. " is not usable") end
    end
    return
  end
  if type(ratios) ~= "table" then error("it has no gear ratios") end
  local forward, hasNeutral = 0, false
  for i = 1, tableSize(ratios) do
    if not isFinite(ratios[i]) then error("its gear ratios are not usable") end
    if ratios[i] == 0 then hasNeutral = true elseif ratios[i] > 0 and hasNeutral then forward = forward + 1 end
  end
  if forward == 0 then error("it has no forward gears") end
end

-- Some mods bring code of their own that decides when the gearbox shifts. A car that doesn't find it
-- starts without any way to drive it. Without a name here the game takes its own code for this type
-- of gearbox. The modes go with it, because a mode that only the mod's code knows would stop the
-- game's. The two places are the ones the game looks in, the first only among the shared files.
local function dropForeignLogic(controller, model)
  if controller.shiftLogicName == nil then return end
  local name = tostring(controller.shiftLogicName)
  local isFound = vehicleCode.exists("controller/vehicleController/shiftLogic/" .. name)
    or vehicleCode.exists("controller/shiftLogic-" .. name, model)
  if isFound then return end
  controller.shiftLogicName = nil
  for _, key in ipairs(modeKeys) do controller[key] = nil end
end

-- model: the vehicle folder of the car it is for. Raises an error if the gearbox can't be used in
-- another car. Returns:
--   gearbox, coupling: their powertrain devices, coupling is nil if the engine drives it directly
--   sections: "gearbox", "vehicleController" and the coupling's name -> that section
function M.resolve(folder, partName, model)
  local root = donorResolver.build(folder, partName, nil, keepGearboxSections)
  local devices = {}
  if type(root.powertrain) == "table" then tableSchema.processTableWithSchemaDestructive(root.powertrain, devices, {}, true) end
  local chain = gearboxChain.find(devices)
  local sections = {}
  for _, name in ipairs(sectionNames) do
    sections[name] = type(root[name]) == "table" and root[name] or {}
    donorResolver.dropUnresolved(sections[name])
  end
  checkRatios(sections.gearbox, chain.gearbox.type)
  dropForeignLogic(sections.vehicleController, model)
  return {gearbox = chain.gearbox, coupling = chain.coupling, sections = sections}
end

return M
