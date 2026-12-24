-- SimpleTune: the game updates the mod while it runs, which runs modScript.lua once more with the
-- old version still in memory. The "old version" here is the same code with another number, so this
-- does not show what a car that still runs the old code can't do. A few seconds.

local modScript = "/scripts/simple_tune/modScript.lua"
local pages = {"engine", "parts", "quickTune", "launch", "dyno", "drivetrain", "gearbox", "tires", "suspension", "steering", "body", "liveData", "presets", "settings"}

return {
  {name = "Update: the new version takes the place of the old one", run = function(t)
    t.spawn("covet", "turbo")
    t.loadCatalog()
    t.tune({power = 1.5})
    local old, version, oldRegistry = simpleTune, simpleTune.version, require("simpleTune/ui/tabRegistry")
    old.version = "0.0.1"
    -- As after a Lua reload, when the game thinks somebody has asked for each of them.
    for name, module in pairs(_G) do
      if type(name) == "string" and name:find("^simpleTune_") then module.__manuallyLoaded__ = true end
    end
    t.rebuild("the update", function() dofile(modScript) end)
    t.check("the mod was loaded again", simpleTune ~= old)
    t.equal("its version", simpleTune.version, version)
    t.check("its files were read again", require("simpleTune/ui/tabRegistry") ~= oldRegistry)
    t.near("the car keeps its tune", simpleTune_tuner.getSettings().power, 1.5)
    t.loadCatalog()
    for _, page in ipairs(pages) do t.tab(page) end
    t.tune(nil)
  end},
  {name = "Update: another mod's update leaves this one alone", run = function(t)
    local loaded = simpleTune
    dofile(modScript)
    t.check("still the same", simpleTune == loaded)
    t.closeWindow()
  end}
}
