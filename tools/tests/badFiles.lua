-- SimpleTune: the mod's own files damaged on purpose, and another mod whose part files are broken.
-- The player's builds must stay whole. About a minute. The tests put every file they touch back.

local cache = require("simpleTune/index/cache")

local sourceFolder = "/lua/ge/extensions/simpleTune/"
local setupsFile, settingsFile, cacheFile = "/settings/simpleTune/setups.json", "/settings/simpleTune/settings.json", "/temp/simpleTune/partsIndex.json"

-- A copy of a module with a memory of its own, so that the running mod keeps its own.
local function loadFresh(name)
  return assert(loadstring(readFile(sourceFolder .. name .. ".lua"), "@" .. name))()
end

local function findCopies()
  return FS:findFiles("/settings/simpleTune/", "setups_backup_*.json", 0, false, false)
end

-- Puts the file back whatever happens.
local function withFile(path, action)
  local original = readFile(path)
  local ok, err = pcall(action)
  if original then writeFile(path, original) elseif FS:fileExists(path) then FS:removeFile(path) end
  if not ok then error(err, 0) end
end

return {
  {name = "Bad files: damaged files of the mod", run = function(t)
    t.expectLog("saved setups") t.expectLog("saved setup that") t.expectLog("damaged build") t.expectLog("Could not read the settings") t.expectLog("parts cache") t.expectLog("list of saved") t.expectLog("unable to decode JSON")
    local playersCopies = findCopies()
    local texts = {"", "{", "null", "5", "[]", "{}", '"text"', "{\"setups\": 5}", '{"setups":[1,"a",{},{"name":""},{"name":5,"settings":{}},{"name":"a","settings":5},{"name":"ok","settings":{"power":1.2},"build":7}]}',
      '{"schemaVersion":"x","setups":{"a":{"name":"b","settings":{}}}}', ("["):rep(3000), "\0\1\2\255", '{"values":{"a":5,"b":"' .. ("x"):rep(5000) .. '"}}'}
    withFile(setupsFile, function()
      for i, text in ipairs(texts) do
        writeFile(setupsFile, text)
        local setups = loadFresh("setups")
        local ok, list = pcall(setups.getAll)
        t.check("setups file " .. i .. " is read without an error", ok and type(list) == "table", list)
        for _, setup in ipairs(ok and list or {}) do t.check("and its setups are usable", type(setup.name) == "string" and type(setup.settings) == "table") end
        t.check("a build can be saved after file " .. i, setups.save("After " .. i, "x", {power = 1}))
        t.check("and is found again", loadFresh("setups").exists("After " .. i))
      end
    end)
    withFile(settingsFile, function()
      for i, text in ipairs(texts) do
        writeFile(settingsFile, text)
        local settings = loadFresh("userSettings")
        t.check("settings file " .. i .. " is read without an error", pcall(settings.get, "power"))
        t.check("and can be written", settings.set("simpleTuneTest", "1") and loadFresh("userSettings").get("simpleTuneTest") == "1")
      end
    end)
    withFile(cacheFile, function()
      for i, text in ipairs(texts) do
        writeFile(cacheFile, text)
        local ok, index = pcall(cache.load)
        t.check("cache file " .. i .. " is not used", ok and index == nil, index)
      end
    end)
    local count = 0
    for _, path in ipairs(findCopies()) do
      if not tableContains(playersCopies, path) then count = count + 1 FS:removeFile(path) end
    end
    -- One copy for each file that was read with a loss, also of those saved within the same second.
    t.check("the damaged files were copied aside", count >= 6, count)
  end},
  {name = "Bad files: part files of a broken mod", run = function(t)
    t.loadCatalog()
    t.expectLog("Skipping") t.expectLog("Could not estimate") t.expectLog("Could not swap to") t.expectLog("Could not fit") t.expectLog("simpletune_test")
    local folder, count = "/vehicles/simpletune_test/", #simpleTune_catalog.getEngines()
    local engine = [=["%s":{"information":{"name":%s},"slotType":"x","powertrain":[["type","name"],["combustionEngine","mainEngine"]],"mainEngine":{%s}}]=]
    -- No part that is only a number: the game's own core/vehicles.lua stops at that in every spawn.
    local texts = {
      cut = '{"mainEngine":{', text = '"mainEngine"', list = '["mainEngine",["mainEngine"]]',
      types = '{"b":{"information":5,"slotType":{},"mainEngine":1},"c":{"information":{},"slotType":[1,{}],"mainEngine":{"torque":5}}}',
      engines = "{" .. table.concat({
        engine:format("st_noTorque", '"No torque"', '"maxRPM":6000'), engine:format("st_noIdle", '"No idle"', '"maxRPM":6000,"torque":[["rpm","torque"],[0,0],[1000,200],[6000,200]]'),
        engine:format("st_words", '{"a":1}', '"maxRPM":"fast","torque":[["rpm","torque"],["a","b"]]'), engine:format("st_deep", '"%s %n ##"', '"maxRPM":1e30,"idleRPM":-5,"friction":1,"torque":[["rpm","torque"],[0,0],[1e30,1e30]]'),
        engine:format("st_../x", '"Path"', '"maxRPM":1')}, ",") .. "}",
      units = '{"st_turbo":{"information":{"name":"T"},"slotType":"x","turbocharger":{"engineDef":[],"pressurePSI":[["a"]]}},"st_sc":{"information":{"name":"S"},"slotType":"x","supercharger":{"type":"roots","pressurePSIPer1kRPM":"$none"}},'
        .. '"st_box":{"information":{"name":"B"},"slotType":"x","powertrain":[["type","name","inputName","inputIndex"],["manualGearbox","gearbox","mainEngine",1]],"gearbox":{"gearRatios":"none"}}}'
    }
    local function rescan(files)
      t.closeWindow()
      simpleTune_catalog.onFilesChanged(files)
      t.loadCatalog()
    end
    local files = {}
    for name, text in pairs(texts) do writeFile(folder .. name .. ".jbeam", text) table.insert(files, {filename = folder .. name .. ".jbeam"}) end
    local ok, err = pcall(function()
      rescan(files)
      t.spawn("covet", "15zxi_M")
      local found = 0
      for _, list in ipairs({simpleTune_catalog.getEngines(), simpleTune_catalog.getGearboxes()}) do
        for _, entry in ipairs(shallowcopy(list)) do
          if entry.folder == "simpletune_test" then
            found = found + 1
            local swap = list == simpleTune_catalog.getGearboxes() and simpleTune_swapper.swapGearbox or simpleTune_swapper.swap
            t.rebuild(entry.id, function() swap(t.state().vehicleId, entry) end)
            t.check(entry.id .. " leaves the car an engine", t.state().info.hasEngine)
          end
        end
      end
      t.note(found .. " of the broken parts are on the lists")
      t.tab("engine")
      t.shot("broken mod")
    end)
    for _, file in ipairs(files) do FS:removeFile(file.filename) end
    FS:directoryRemove(folder)
    rescan(files)
    if not ok then error(err, 0) end
    t.equal("the list is as before", #simpleTune_catalog.getEngines(), count)
  end}
}
