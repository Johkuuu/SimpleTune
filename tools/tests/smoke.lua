-- SimpleTune: the main features on two cars and a trailer, in about 20 seconds. Run it after every change.

local pages = {"engine", "parts", "quickTune", "launch", "dyno", "drivetrain", "gearbox", "tires", "suspension", "steering", "body", "liveData", "presets", "settings"}

local function openEveryPage(t)
  for _, page in ipairs(pages) do
    if page ~= "engine" and page ~= "parts" or t.state().info.deviceType ~= "electricMotor" then t.tab(page) end
  end
end

return {
  {name = "Turbo car: every page opens", run = function(t)
    local info = t.spawn("covet", "turbo")
    t.check("it has an engine", info.hasEngine)
    t.check("it has a turbo", info.hasTurbocharger)
    t.loadCatalog()
    openEveryPage(t)
    t.shot("covet settings")
  end},
  {name = "Quick Tune: power follows the slider and never adds up", run = function(t)
    local stock = t.tune({power = 1.01}).power / 1.01
    t.near("power at 150 %", t.tune({power = 1.5}).power, stock * 1.5, 0.01)
    t.near("power at 200 %", t.tune({power = 2}).power, stock * 2, 0.01)
    t.near("power at 150 % again", t.tune({power = 1.5}).power, stock * 1.5, 0.01)
    t.near("stock again", t.tune(nil).power, stock, 0.005)
  end},
  {name = "Quick Tune: a real click on a button", run = function(t)
    t.tab("quickTune")
    local old = t.state().result
    t.click("Track +60%")
    t.wait("the output after the click", function() return t.state().result ~= old end, 10)
    t.near("the power setting", simpleTune_tuner.getSettings().power, 1.6)
    t.shot("quick tune")
    t.tune(nil)
  end},
  {name = "Engine swap and back", run = function(t)
    local own = t.state().result.power
    local vehicleId = t.state().vehicleId
    local engine = t.pickEngine()
    if not t.check("an engine to swap in", engine) then return end
    local info = t.rebuild("the swap", function() simpleTune_swapper.swap(vehicleId, engine) end)
    t.check("the swap was applied", info.swap and info.swap.applied)
    t.check("more power than before", t.state().result.power > own, t.state().result.power)
    openEveryPage(t)
    info = t.rebuild("the own engine", function() simpleTune_swapper.restore(vehicleId) end)
    t.check("no swap any more", info.swap == nil)
    t.near("the own power", t.state().result.power, own, 0.01)
  end},
  {name = "A build survives a build code", run = function(t)
    local buildCode = require("simpleTune/share/buildCode")
    t.tune({power = 1.3})
    local build = simpleTune_builds.getCurrent()
    local name = 'Smoke 17" \\ [1]'
    local code = buildCode.fromSetup({name = name, engine = t.state().info.displayName, settings = simpleTune_tuner.getSettings(), build = build})
    t.check("a code was made", type(code) == "string", code)
    local setup = buildCode.toSetup(code)
    t.check("the code can be read", type(setup) == "table", setup)
    t.equal("its name", setup.name, name)
    t.near("its power setting", setup.settings.power, 1.3)
    t.equal("its model", setup.build.model, build.model)
    t.tune(nil)
  end},
  {name = "A code shared earlier can still be read", run = function(t)
    -- Made with 1.2.0. If this fails, every code players have shared is broken: raise codeVersion instead.
    local setup = require("simpleTune/share/buildCode").toSetup("ST1-AHyjDwDII+9ANTjw9wBmGHsyfXXqiI/4hsEAztM4Ap1uOmQQXUctK+AakJXLeS01zLUt"
      .. "YA8peAx+6EcxKVQUm7qd7es3l/TWZ/m0xCQEpa3dc7rbmDdbXhYJdRu2xZ8k/ecqIBzj0TuqVzTMFO5twRXm7cX44N37E4w1XegVg/hxdw")
    if not t.check("the code can be read", type(setup) == "table", setup) then return end
    t.equal("its name", setup.name, "Kept from 1.2.0")
    t.equal("its model", setup.build.model, "covet")
    t.equal("its engine part", setup.build.carParts["/covet_body/covet_engine/"], "covet_engine_dohc")
    t.equal("its gearbox", setup.build.gearbox.id, "common/etk_transmission_6M")
    t.near("its power setting", setup.settings.power, 1.3)
    t.near("its second gear", setup.settings.gear2, 2.1)
    t.near("its front grip", setup.build.tires.gripFront, 1.2)
  end},
  {name = "Electric car: every page opens, power follows the slider", run = function(t)
    local info = t.spawn("vivace", "vivace_E")
    t.equal("the kind of engine", info.deviceType, "electricMotor")
    openEveryPage(t)
    local stock = t.tune({power = 1.01}).power / 1.01
    t.near("power at 150 %", t.tune({power = 1.5}).power, stock * 1.5, 0.02)
    t.near("stock again", t.tune(nil).power, stock, 0.01)
  end},
  {name = "A trailer without an engine does no harm", run = function(t)
    local info = t.spawn("tsfb", "unloaded")
    t.check("no engine", not info.hasEngine)
    openEveryPage(t)
    t.closeWindow()
  end}
}
