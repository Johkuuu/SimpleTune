-- SimpleTune: the list of engines and gearboxes, and the warnings about an engine's limits.
-- About half a minute.

local widgets = require("simpleTune/ui/widgets")
local warnings = require("simpleTune/ui/warnings")

local figures = {"torque", "maxRPM", "fuel", "isTraffic", "mod"}

-- Whether the page warns about too many revs, without drawing anything.
local function warnsAboutRevs(state)
  local original, hasWarned = widgets.status, false
  widgets.status = function(_, title) hasWarned = hasWarned or title:find("Too many revs", 1, true) ~= nil end
  local ok, err = pcall(warnings.drawRevs, state)
  widgets.status = original
  if not ok then error(err, 0) end
  return hasWarned
end

return {
  {name = "Catalog: only engines that are the same are left out", run = function(t)
    t.loadCatalog()
    local kept, hidden = {}, 0
    for _, engine in ipairs(simpleTune_catalog.getEngines()) do
      local key = engine.from .. "|" .. engine.displayName
      kept[key] = kept[key] or {}
      if not engine.isDuplicate then table.insert(kept[key], engine) end
    end
    for _, engine in ipairs(simpleTune_catalog.getEngines()) do
      if engine.isDuplicate then
        hidden = hidden + 1
        local hasTwin = false
        for _, other in ipairs(kept[engine.from .. "|" .. engine.displayName]) do
          local isTwin = true
          for _, key in ipairs(figures) do isTwin = isTwin and other[key] == engine[key] end
          hasTwin = hasTwin or isTwin
        end
        t.check(engine.id .. " is on the list under another name", hasTwin)
      end
    end
    t.note(hidden .. " left out")
  end},
  {name = "Catalog: changed vehicle files are noticed", run = function(t)
    t.loadCatalog()
    simpleTune_catalog.onFilesChanged({{filename = "/vehicles/covet/covet.pc"}, {filename = "/levels/x/main.level.json"}})
    t.equal("other files change nothing", simpleTune_catalog.getStatus(), "ready")
    t.closeWindow()
    simpleTune_catalog.onFilesChanged({{filename = "/vehicles/covet/covet_engine.jbeam"}})
    t.equal("a part file does", simpleTune_catalog.getStatus(), "idle")
    local count, clock = #simpleTune_catalog.getEngines(), hptimer()
    t.loadCatalog()
    t.equal("the list is whole again", #simpleTune_catalog.getEngines(), count)
    t.note(string.format("read again in %.1f s", clock:stop() / 1000))
  end},
  {name = "Catalog: too many revs", run = function(t)
    t.spawn("covet", "15zxi_M")
    local info, stock = t.state().info, t.state().info.stock
    t.check("a stock car: no warning", not warnsAboutRevs(t.state()))
    local state = {info = {stock = setmetatable({revLimit = stock.physicalRPM + 500}, {__index = stock})}}
    t.check("a car that comes with a limit beyond what the engine takes", warnsAboutRevs(state))
    t.tune({revLimit = math.floor(info.stock.physicalRPM + 0.5)})
    t.check("the limit set to just what it takes: no warning", not warnsAboutRevs(t.state()))
    t.tune({revLimit = info.stock.physicalRPM + 100})
    t.check("the limit set beyond it", warnsAboutRevs(t.state()))
    t.tune(nil)
  end}
}
