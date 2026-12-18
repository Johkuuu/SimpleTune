-- SimpleTune: recognizes the slots that hold drivetrain parts.
-- Looks at what the parts do, so it also works for cars from other mods.

local M = {}

local jbeamIO = require("jbeam/io")

local categoryOrder = {motor = 0, gearbox = 1, transferCase = 2, differential = 3, finalDrive = 4, clutch = 5, converter = 6}

-- Reading a part is slow, so slots that can't be relevant are skipped by name.
local slotWords = {"trans", "diff", "finaldrive", "flywheel", "converter", "clutch", "gearbox", "rangebox", "ratio"}

local gearboxTypes = {manualGearbox = true, automaticGearbox = true, dctGearbox = true, cvtGearbox = true, sequentialGearbox = true}
local motorTypes = {combustionEngine = true, electricMotor = true}
-- In an electric car these can hold a motor. Without the main one the car has no drive.
local motorSlotWords = {"engine", "motor"}
local mainMotorWord = "engine"

local function containsWord(slotName, words)
  local name = slotName:lower()
  for _, word in ipairs(words) do
    if name:find(word, 1, true) then return true end
  end
  return false
end

local function readDevices(part)
  local types, hasTransferCase = {}, false
  for _, row in ipairs(type(part.powertrain) == "table" and part.powertrain or {}) do
    if type(row) == "table" and type(row[1]) == "string" then
      types[row[1]] = true
      if tostring(row[2]):lower():find("transfer", 1, true) then hasTransferCase = true end
    end
  end
  return types, hasTransferCase
end

local function containsAny(types, wanted)
  for deviceType in pairs(types) do
    if wanted[deviceType] then return true end
  end
  return false
end

-- Parts without a device of their own only adjust one that another part brings.
local function getAdjustedCategory(part)
  for name, section in pairs(part) do
    if type(name) == "string" and type(section) == "table" then
      -- The ratio of a differential, shaft or torsion reactor. A retarder is a brake.
      if section.gearRatio and name ~= "retarder" then return "finalDrive" end
      if name == "clutch" and section.additionalEngineInertia then return "clutch" end
      if name:find("^torqueConverter") and section.converterDiameter then return "converter" end
    end
  end
end

-- Returns a category, "motor" for parts with their own engine, or nil.
local function getCategory(part)
  local types, hasTransferCase = readDevices(part)
  if part.mainEngine or containsAny(types, motorTypes) then return "motor" end
  if containsAny(types, gearboxTypes) then return "gearbox" end
  if types.rangeBox or types.splitShaft or hasTransferCase then return "transferCase" end
  if types.differential then return "differential" end
  if types.torsionReactor and tableSize(types) == 1 then return "finalDrive" end
  if tableIsEmpty(types) then return getAdjustedCategory(part) end
end

local function isElectricMotor(part)
  return readDevices(part).electricMotor == true
end

-- A slot of an electric car that holds a motor: only its electric motors are offered.
local function classifyMotorSlot(ioCtx, slotName, partNames)
  local hidden, hasMotor = {}, false
  for _, partName in ipairs(partNames) do
    local isMotor = isElectricMotor(jbeamIO.getPart(ioCtx, partName) or {})
    hasMotor = hasMotor or isMotor
    hidden[partName] = not isMotor
  end
  if not hasMotor then return nil end
  hidden[""] = containsWord(slotName, {mainMotorWord})
  return {category = "motor", order = categoryOrder.motor, kinds = {motor = true}, hidden = hidden}
end

local function isElectricCar()
  local info = simpleTune_bridge.getState().info
  return info ~= nil and info.deviceType == "electricMotor"
end

-- Returns a function for slotReader.read.
function M.newClassifier(ioCtx)
  local isElectric = isElectricCar()
  return function(slotName, partNames)
    local isRelevant = containsWord(slotName, slotWords)
    if isElectric and (isRelevant or containsWord(slotName, motorSlotWords)) then
      local motorSlot = classifyMotorSlot(ioCtx, slotName, partNames)
      if motorSlot then return motorSlot end
    end
    if not isRelevant then return nil end
    local category
    local hidden = {}
    for _, partName in ipairs(partNames) do
      local partCategory = getCategory(jbeamIO.getPart(ioCtx, partName) or {})
      if partCategory == "motor" then hidden[partName] = true else category = category or partCategory end
    end
    if not category then return nil end
    -- A car still drives without one of its differentials, but not without the rest.
    hidden[""] = category ~= "differential"
    return {category = category, order = categoryOrder[category], kinds = {[category] = true}, hidden = hidden}
  end
end

return M
