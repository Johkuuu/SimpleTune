-- SimpleTune: the game updates the mod while it runs, which runs modScript.lua once more with the
-- old version still in memory. A few seconds.

local modScript = "/scripts/simple_tune/modScript.lua"
local pages = {"engine", "parts", "quickTune", "launch", "dyno", "drivetrain", "gearbox", "tires", "suspension", "steering", "body", "liveData", "presets", "settings"}

return {
  {name = "Update: the new version takes over at once", run = function(t)
    t.spawn("covet", "turbo")
    t.loadCatalog()
    t.tune({power = 1.5})
    local old, version, oldRegistry = simpleTune, simpleTune.version, require("simpleTune/ui/tabRegistry")
    old.version = "0.0.1"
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
