-- SimpleTune: the gearbox swap in the default configuration of every car model, the game's and
-- those of other mods, one test for each. Takes about 6 minutes and doesn't drive, see
-- gearbox.lua for that. "gearboxCars:covet" runs it for one model.

local readBox = [[
  local g, e = powertrain.getDevice("gearbox"), powertrain.getDevice("mainEngine")
  return {type = g and g.type, engine = e and e.type, rpm = e and e.outputAV1 and e.outputAV1 * 30 / math.pi, idle = e and e.idleRPM}]]

local kinds = {Car = true, Truck = true, Automation = true, Traffic = true, ["Heavy Machinery"] = true}

local function checkSwap(t, model, config)
  t.loadCatalog()
  t.spawn(model, config)
  local own = t.car(readBox)
  if own.engine ~= "combustionEngine" or not own.type then
    t.note("no gearbox behind a combustion engine")
    return
  end
  local gearbox = simpleTune_catalog.findGearbox("common", own.type == "automaticGearbox" and "etk_transmission_6M" or "etk_transmission_8A")
  local vehicleId = t.state().vehicleId
  local info = t.rebuild("the swap", function() simpleTune_swapper.swapGearbox(vehicleId, gearbox) end)
  t.check("applied", info.gearboxSwap and info.gearboxSwap.applied)
  t.equal("type", t.car(readBox).type, gearbox.gearboxType)
  t.sleep(0.5)
  local now = t.car(readBox)
  t.check("the engine runs", (now.rpm or 0) > (now.idle or 0) * 0.6, now.rpm)
  local driveline = info.stock and info.stock.driveline or {}
  t.check("it drives wheels", driveline.front or driveline.rear)
end

local tests = {}
for _, model in ipairs(core_vehicles.getModelList(true).models) do
  -- A configuration the player has saved stays behind when the mod with its car is removed.
  local hasFiles = model.key and #FS:findFiles("/vehicles/" .. model.key .. "/", "*.jbeam", -1, false, false) > 0
  if hasFiles and kinds[model.Type] and type(model.default_pc) == "string" then
    table.insert(tests, {name = "Gearbox in " .. model.key .. " " .. model.default_pc,
      run = function(t) checkSwap(t, model.key, model.default_pc) end})
  end
end
table.sort(tests, function(a, b) return a.name < b.name end)
return tests
