-- SimpleTune: the gearbox swap in one configuration of every car model, the game's and those
-- of other mods. Takes about 5 minutes and doesn't drive, see gearbox.lua for that.

local readBox = [[
  local g, e = powertrain.getDevice("gearbox"), powertrain.getDevice("mainEngine")
  return {type = g and g.type, engine = e and e.type, rpm = e and e.outputAV1 and e.outputAV1 * 30 / math.pi, idle = e and e.idleRPM}]]

-- Model -> the name of its default configuration, for everything that can have an engine.
local function getCars()
  local cars = {}
  for _, model in ipairs(core_vehicles.getModelList(true).models) do
    if model.Type == "Car" or model.Type == "Truck" or model.Type == "Automation" or model.Type == "Traffic" then
      local config = model.default_pc
      if type(config) == "string" then table.insert(cars, {model = model.key, config = config}) end
    end
  end
  table.sort(cars, function(a, b) return a.model < b.model end)
  return cars
end

return {
  {name = "Gearbox: into every car model", run = function(t)
    t.loadCatalog()
    local automatic = simpleTune_catalog.findGearbox("common", "etk_transmission_8A")
    local manual = simpleTune_catalog.findGearbox("common", "etk_transmission_6M")
    local swapped, left = 0, {}
    for _, car in ipairs(getCars()) do
      t.spawn(car.model, car.config)
      local own = t.car(readBox)
      if own.engine == "combustionEngine" and own.type then
        local gearbox = own.type == "automaticGearbox" and manual or automatic
        local what, vehicleId = car.model .. " " .. car.config, t.state().vehicleId
        local info = t.rebuild(what, function() simpleTune_swapper.swapGearbox(vehicleId, gearbox) end)
        t.check(what .. ": applied", info.gearboxSwap and info.gearboxSwap.applied)
        t.equal(what .. ": type", t.car(readBox).type, gearbox.gearboxType)
        t.sleep(0.5)
        local now = t.car(readBox)
        t.check(what .. ": the engine runs", (now.rpm or 0) > (now.idle or 0) * 0.6, now.rpm)
        local driveline = info.stock and info.stock.driveline or {}
        t.check(what .. ": it drives wheels", driveline.front or driveline.rear)
        swapped = swapped + 1
      else
        table.insert(left, car.model)
      end
    end
    t.note(swapped .. " cars swapped. Left out: " .. table.concat(left, ", "))
  end}
}
