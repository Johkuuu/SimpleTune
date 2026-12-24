-- SimpleTune: complete builds (engine, parts, drivetrain and tuning settings).
-- Responsibility: describe the current vehicle as a build and fit a build again.
-- Saving them to a file is up to setups.lua.
--
-- Build: model, vehicleName: the car it was made with
--        engine:    the swapped engine, nil if the car had its own (see vehicleConfig.lua)
--        ownEngine: the car's own engine in the same format, for use in other cars
--        gearbox:   the swapped gearbox, nil if the car had its own (see vehicleConfig.lua)
--        kits:      turbo and supercharger kits (see boostKits.lua), nil if there are none
--        carParts:  slot path -> part name, only fits the same model
--        otherParts: same for parts the player doesn't see on any tab (see hiddenParts.lua)
--        tires:     grip and pressure settings (see tireTuner.lua), only for the same model
--        chassis:   suspension and brake settings (see chassisTuner.lua), same here
--        alignment: wheel alignment values (see steering.lua), same here
--        body:      weight and aero settings (see bodyTuner.lua), same here
--        details:   list of text lines for the player
--        isElectric: made with an electric car. It has no engine to pass on, and its
--                   motors are among the carParts.

local M = {}

M.dependencies = {"simpleTune_bridge", "simpleTune_catalog", "simpleTune_parts", "simpleTune_drivetrain", "simpleTune_tires",
  "simpleTune_suspension", "simpleTune_steering", "simpleTune_body", "simpleTune_tuner", "simpleTune_tireTuner", "simpleTune_chassisTuner",
  "simpleTune_bodyTuner", "simpleTune_boostKits"}

local carParts = require("simpleTune/parts/carParts")
local hiddenParts = require("simpleTune/parts/hiddenParts")
local missingParts = require("simpleTune/parts/missingParts")
local partsList = require("simpleTune/parts/partsList")
local slotTree = require("simpleTune/parts/slotTree")
local vehicleConfig = require("simpleTune/vehicleConfig")

local logTag = "simpleTune"

-- {vehicleId, model, build, enginePart, settings, tires, chassis, body, alignment, isSameModel, isReady, time}, waits until the
-- vehicle is rebuilt. alignment: the build's values, until they are checked against the fitted parts.
local pendingTune
local pendingSeconds = 30 -- a rebuild that takes longer has failed

local function getModel(vehicleId)
  local vehicle = vehicleId and getObjectByID(vehicleId)
  return vehicle and vehicle.JBeam
end

local function isForCurrentModel(build)
  return build.model == getModel(simpleTune_bridge.getState().vehicleId)
end

local function isElectricCar()
  local info = simpleTune_bridge.getState().info
  return info ~= nil and info.deviceType == "electricMotor"
end

-- Electric and combustion cars can't use each other's builds: some models come as
-- both, and the parts of one would break the other. A car left without any engine or
-- motor can be put right with any build of its own model.
local function fitsCurrentDrive(build)
  local info = simpleTune_bridge.getState().info
  if info and not info.hasEngine then return isForCurrentModel(build) end
  return (build.isElectric == true) == isElectricCar()
end

-- The engine's own slots start at its slot in the car, but at "/" in a swapped engine.
local function describeOwnEngine(model, info, enginePath, slots)
  local engine = simpleTune_catalog.findEngine(model, info.partName)
  if not engine or not enginePath then return nil end
  local parts = {}
  for _, slot in ipairs(slots) do
    if slotTree.isInside(slot.path, enginePath) and not simpleTune_parts.isCarCategory(slot.category) then
      parts[slot.path:sub(#enginePath)] = slot.chosen
    end
  end
  return {id = engine.id, folder = engine.folder, part = engine.part, name = info.displayName, mod = engine.mod, parts = parts}
end

-- otherSlots: lists of slots that always belong to the car
local function describe(state, slots, otherSlots)
  local vehicleId, info = state.vehicleId, state.info
  local tree = vehicleConfig.getPartsTree(vehicleId)
  local build = {model = getModel(vehicleId), vehicleName = info.vehicleName, carParts = {}, details = {}}
  for _, slot in ipairs(slots) do
    if slot.source == "car" then build.carParts[slot.path] = slot.chosen end
    table.insert(build.details, slot.label .. ": " .. slot.chosenName)
  end
  for _, list in ipairs(otherSlots) do
    for _, slot in ipairs(list) do
      build.carParts[slot.path] = slot.chosen
      table.insert(build.details, slot.label .. ": " .. slot.chosenName)
    end
  end
  build.tires = deepcopy(simpleTune_tireTuner.getSettings())
  build.chassis = deepcopy(simpleTune_chassisTuner.getSettings())
  build.body = deepcopy(simpleTune_bodyTuner.getSettings())
  build.alignment = simpleTune_steering.getAlignmentValues()

  build.gearbox = info.gearboxSwap and info.gearboxSwap.applied and vehicleConfig.getEntry(vehicleId).gearbox or nil
  build.kits = simpleTune_boostKits.getCurrent()
  -- What was swapped or added comes first, as the window only shows the first lines.
  for _, kit in pairs(build.kits or {}) do table.insert(build.details, 1, "Kit: " .. tostring(kit.name)) end
  if build.gearbox then table.insert(build.details, 1, "Gearbox: " .. tostring(build.gearbox.name)) end

  if info.deviceType == "electricMotor" then
    build.isElectric = true
  elseif info.swap and info.swap.applied then
    build.engine = vehicleConfig.getEntry(vehicleId).engine
  else
    local engineSlot = slotTree.findPart(tree, info.partName)
    if engineSlot then build.carParts[engineSlot.path] = info.partName end
    build.ownEngine = describeOwnEngine(build.model, info, engineSlot and engineSlot.path, slots)
  end
  build.otherParts = hiddenParts.find(build.model, tree, build.carParts)
  return build
end

-- Needs a loaded catalog. Returns nil if the vehicle can't be described.
local function getCurrent()
  local state = simpleTune_bridge.getState()
  if not state.info or not state.info.hasEngine then return nil end
  -- An electric car has no engine parts. Its motors are drivetrain parts.
  local slots, otherSlots = isElectricCar() and {} or simpleTune_parts.getSlots(), {}
  if not slots then return nil end
  for i, group in ipairs({simpleTune_drivetrain, simpleTune_tires, simpleTune_suspension, simpleTune_steering, simpleTune_body}) do
    otherSlots[i] = group.getSlots()
    if not otherSlots[i] then return nil end
  end
  local ok, build = pcall(describe, state, slots, otherSlots)
  if ok then return build end
  log("E", logTag, "Could not read the build: " .. tostring(build))
end

-- The engine to swap in, nil if the car's own one is the right one.
local function getEngineToFit(build)
  return build.engine or not isForCurrentModel(build) and build.ownEngine or nil
end

-- Returns the number of car parts that don't exist any more, and of those without a slot.
local function fitBuild(vehicleId, build)
  local entry, tree, vars, skipped, unplaced = vehicleConfig.getEntry(vehicleId), nil, nil, 0, 0
  if isForCurrentModel(build) then
    tree = vehicleConfig.getPartsTree(vehicleId)
    if build.alignment then -- builds from before 0.18.0 have none and leave the alignment alone
      vars = simpleTune_steering.getVarsWith(vehicleId, build.alignment)
      entry.originalAlignment = simpleTune_steering.getOriginals()
    end
    local ioCtx = carParts.getIoCtx(vehicleId)
    local parts = tableMerge(shallowcopy(build.otherParts or {}), build.carParts or {})
    entry.originalParts, skipped, unplaced = partsList.fit(ioCtx, tree, entry.originalParts, parts)
  end
  entry.engine = deepcopy(getEngineToFit(build))
  -- Another car only changes its gearbox if the build has a swapped one. One that is gone, for
  -- example because its mod was removed, is left out, see missingParts.lua.
  if build.gearbox and not missingParts.findGearbox(build) then
    entry.gearbox = deepcopy(build.gearbox)
  elseif isForCurrentModel(build) then
    entry.gearbox = nil
  end
  entry.kits = missingParts.getKits(build) -- builds from before 0.20.0 have none
  vehicleConfig.save(vehicleId, entry, tree, vars)
  return skipped, unplaced
end

-- Rebuilds the vehicle in place, then applies the tuning settings.
-- Returns nil if everything was fitted, otherwise a message for the player.
local function load(build, settings)
  if not fitsCurrentDrive(build) then
    return build.isElectric and "This build is for an electric car." or "This build is for a car with a combustion engine."
  end
  local missing = missingParts.findEngine(build)
  if missing then return missing end

  local engine = getEngineToFit(build)
  if not engine and not build.isElectric and not isForCurrentModel(build) then
    return "This build's engine can't be moved to another car. Use its tune only, or load it on the same model."
  end
  local vehicleId = simpleTune_bridge.getState().vehicleId
  pendingTune = {
    vehicleId = vehicleId, model = getModel(vehicleId), build = build, enginePart = engine and engine.part,
    settings = settings, tires = build.tires, chassis = build.chassis, body = build.body, isSameModel = isForCurrentModel(build), time = os.time()
  }
  log("I", logTag, string.format("Loading a build from %s with engine %s", tostring(build.model), engine and tostring(engine.id) or "the car's own"))
  if build.isElectric and not pendingTune.isSameModel then
    pendingTune.isReady = true -- another electric car keeps its own motors, so only the tune is used
    return nil
  end
  local ok, result, unplaced = pcall(fitBuild, vehicleId, build)
  if ok then
    pendingTune.time = os.time() -- the rebuild itself can take long
    if pendingTune.isSameModel then pendingTune.alignment = build.alignment end
    return missingParts.findExtras(build, result, unplaced)
  end
  pendingTune = nil
  log("E", logTag, "Could not load the build: " .. tostring(result))
  return "The build could not be loaded. See the console for details."
end

-- The tune waits for one spawned car only. A car the player picks in its place gets the same ID
-- and can be the same model with the same engine, so the tune is given up as soon as the game
-- replaces or removes the car. A rebuild, which the tune waits for, raises neither of the two.
local function onVehicleGone(vehicleId)
  if not pendingTune or pendingTune.vehicleId ~= vehicleId then return end
  pendingTune = nil
  log("I", logTag, "The car was replaced before the build was fitted, so its tune is not applied")
end

-- Checked as well, in case the car was changed in a way the game doesn't tell about: the car
-- must still be the model the build was loaded into, with the engine the build put into it.
local function onSimpleTuneEngineReady(vehicleId, info)
  if not pendingTune or pendingTune.vehicleId ~= vehicleId then return end
  local engine = vehicleConfig.getEntry(vehicleId).engine
  if pendingTune.model == getModel(vehicleId) and pendingTune.enginePart == (engine and engine.part) then
    pendingTune.isReady = true
    local settings = missingParts.getTune(pendingTune.build, pendingTune.settings or {}, info)
    if not settings then log("W", logTag, "The build's engine could not be fitted, so its tune is not applied") end
    pendingTune.settings = settings
  else
    pendingTune = nil
  end
end

-- The build's parts are in the car now, so its alignment values can be limited to the ranges
-- those parts really have (see steering.lua). Returns true if the car is rebuilt for it:
-- the tune then waits for that rebuild, so that it is applied to the final car.
local function finishAlignment()
  local values = pendingTune.alignment
  pendingTune.alignment = nil -- only once, also if it fails
  if type(values) ~= "table" then return false end
  local ok, isRebuilding = pcall(simpleTune_steering.finishAlignment, pendingTune.vehicleId, values)
  if not ok then
    log("E", logTag, "Could not check the build's wheel alignment: " .. tostring(isRebuilding))
    return false
  end
  if isRebuilding then pendingTune.isReady, pendingTune.time = false, os.time() end
  return isRebuilding == true
end

-- One frame later, so that the tuner knows the new engine for sure.
local function onUpdate()
  if not pendingTune then return end
  -- The player is in another car: the tune waits until they are back, which makes the car
  -- report again.
  if simpleTune_bridge.getState().vehicleId ~= pendingTune.vehicleId then
    pendingTune.isReady, pendingTune.time = false, os.time()
    return
  end
  if not pendingTune.isReady then
    -- Otherwise the tune would be applied to some later respawn of this vehicle.
    if os.time() - pendingTune.time > pendingSeconds then
      pendingTune = nil
      log("W", logTag, "The car did not come back in time, so the build's tune is not applied")
    end
    return
  end
  if finishAlignment() then return end -- the car is rebuilt once more first
  -- Another car keeps its own gearbox, so gearing made for this one wouldn't fit.
  local apply = pendingTune.isSameModel and simpleTune_tuner.setAll or simpleTune_tuner.setEngine
  if pendingTune.settings then apply(pendingTune.settings) end
  -- Older builds have no tires (before version 0.10.0), chassis (0.11.0) or body (0.12.0).
  local tuners = {tires = simpleTune_tireTuner, chassis = simpleTune_chassisTuner, body = simpleTune_bodyTuner}
  for name, tuner in pairs(tuners) do
    if pendingTune.isSameModel and pendingTune[name] then tuner.setAll(pendingTune[name]) end
  end
  pendingTune = nil
end

M.onSimpleTuneEngineReady = onSimpleTuneEngineReady
M.onVehicleReplaced = onVehicleGone
M.onVehicleDestroyed = onVehicleGone
M.onUpdate = onUpdate

M.getCurrent = getCurrent
M.isForCurrentModel = isForCurrentModel
M.fitsCurrentDrive = fitsCurrentDrive
M.load = load

return M
