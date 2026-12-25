-- SimpleTune: the list of engines and gearboxes, and the warnings about an engine's limits.
-- Also which mod a file belongs to. About half a minute.

local modFiles = require("simpleTune/index/modFiles")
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

-- One file of every active mod that has vehicle files or is SimpleTune itself. Returns filename -> name of
-- the mod, found without modFiles.lua: by the name of the mod's archive or folder in the file's real path.
local function findModFiles(t)
  local places, found, left = {}, {}, 0
  for name, mod in pairs(core_modmanager.getMods()) do
    if mod.active then
      places[name], left = "/" .. mod.fullpath:lower():match("([^/\\]+)[/\\]*$") .. "/", left + 1
    end
  end
  local files = FS:findFiles("/vehicles/", "*.jbeam", -1, false, false)
  table.insert(files, "/lua/ge/extensions/simpleTune.lua")
  for i, filename in ipairs(files) do
    local realPath = FS:getFileRealPath(filename):gsub("\\", "/"):lower()
    local source = realPath:match("/mods/unpacked/[^/]+/") or realPath:match("/mods/.-%.zip/") or ""
    for name, place in pairs(places) do
      if source:sub(-#place) == place then
        found[filename], places[name] = name, nil
        break
      end
    end
    if i % 100 == 0 then t.frames() end
  end
  return found
end

-- The forms in which a path inside the user folder could be written. The game uses the first one.
local pathForms = {
  {name = "as the game gives them", change = function(path) return path end},
  {name = "full paths with \"\\\"", change = function(path) return ((FS:getUserPath() .. path:sub(2)):gsub("/", "\\")) end},
  {name = "full paths with \"/\"", change = function(path) return (FS:getUserPath():upper():gsub("\\", "/") .. path:sub(2)) end},
  {name = "without the first \"/\"", change = function(path) return path:sub(2) end},
  {name = "folders without the last \"/\"", change = function(path) return (path:gsub("/$", "")) end}
}

-- Runs action while the game reports its mods with their paths in another form and with titles of our own.
local function withMods(changePath, action)
  local manager, mods = core_modmanager, {}
  local original = manager.getMods
  for name, mod in pairs(original()) do
    mods[name] = {active = mod.active, stat = mod.stat, modData = {title = "Title of " .. name},
      fullpath = changePath(mod.fullpath), unpackedPath = mod.unpackedPath and changePath(mod.unpackedPath)}
  end
  manager.getMods = function() return mods end
  local ok, err = pcall(action)
  manager.getMods = original
  if not ok then error(err, 0) end
end

return {
  {name = "Catalog: every file is told to belong to its mod", run = function(t)
    local files, key, lookup = findModFiles(t), modFiles.getKey(), modFiles.newLookup()
    local mods, count, stamps = core_modmanager.getMods(), 0, {}
    for filename, name in pairs(files) do
      local title = mods[name].modData and mods[name].modData.title
      local stamp, found = lookup(filename)
      count, stamps[filename] = count + 1, stamp
      t.equal("the mod of " .. filename, found, title and title ~= "" and title or name)
    end
    t.check("SimpleTune itself is among them", files["/lua/ge/extensions/simpleTune.lua"])
    t.note(count .. " mods")
    local stamp, title = lookup("/vehicles/covet/covet_engine.jbeam")
    t.check("a file of the game has no mod", stamp == "game" and title == nil, title)
    for _, form in ipairs(pathForms) do
      withMods(form.change, function()
        local changed = modFiles.newLookup()
        for filename, name in pairs(files) do
          stamp, title = changed(filename)
          t.equal(form.name .. ": the mod of " .. filename, title, "Title of " .. name)
          t.equal(form.name .. ": the stamp of " .. filename, stamp, stamps[filename])
        end
        t.equal(form.name .. ": the key of all mods", modFiles.getKey(), key)
      end)
    end
  end},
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
