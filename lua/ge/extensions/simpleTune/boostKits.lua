-- SimpleTune: the turbo and supercharger kits, two choices in the engine part list
-- that are no parts of the game.
-- Responsibility: offer every whole turbo and supercharger, the game's and those of other mods, for the current
-- engine, and store the chosen ones in the car's config. They are fitted while the car
-- is rebuilt, see swap/boostKit.lua.
--
-- Custom Turbo Manifold: a made-up exhaust manifold that takes any turbo.
-- Belt Supercharger Kit: a made-up bracket and belt drive that takes any supercharger.
-- Both can be fitted at the same time.

local M = {}

M.dependencies = {"simpleTune_bridge", "simpleTune_catalog", "simpleTune_swapper", "simpleTune_parts"}

local slotReader = require("simpleTune/parts/slotReader")
local vehicleConfig = require("simpleTune/vehicleConfig")

local logTag = "simpleTune"
local sharedFolder = "common"

-- order: after the engine's own slots, see engineSlots.lua
local kits = {
  {kind = "turbocharger", label = "Custom Turbo Manifold", category = "turboKit", order = 20},
  {kind = "supercharger", label = "Belt Supercharger Kit", category = "superchargerKit", order = 21}
}
local noneOption = {part = "", name = "Not fitted"}

-- Words in a part name that say nothing about which engine it was made for.
local plainWords = {turbo = true, turbocharger = true, turbos = true, supercharger = true, intake = true, engine = true,
  sc = true, sc2 = true}
local unitWords = {supercharger = "Supercharger"} -- left out of the names, which are all "Stage 2 Supercharger"

local rows       -- one per kit, made once per parts index
local source     -- the list of slots the shown list was made from
local shown      -- that list with the kit rows added
local fitted     -- {vehicleId, kits}: what the car's config asks for, nil if it has to be read again

-- "vivace_turbo_i4_2.0_petrol_stage3" -> "i4 2.0 petrol stage3". Many cars call several
-- turbos "Stock Turbocharger", and this tells them apart.
-- title: the name it is shown with. A "stage2" next to "Stage 2" would only repeat it.
local function describePart(unit, title)
  local words = {}
  local shownStage = title:lower():match("stage%s*(%d+)")
  for word in unit.part:gmatch("[^_]+") do
    local isCarName = #words == 0 and unit.folder ~= sharedFolder and unit.folder:find(word, 1, true) == 1
    local isRepeat = shownStage ~= nil and word:lower() == "stage" .. shownStage
    if not isCarName and not isRepeat and not plainWords[word:lower()] then table.insert(words, word) end
  end
  return table.concat(words, " ")
end

-- "Bruckell Nine - Stage 2 (v8 ohv)" for a supercharger: its row already says what it is.
local function newOption(unit, kind)
  local title = unit.displayName
  if unitWords[kind] then title = title:gsub("%s*" .. unitWords[kind] .. "s?", "") end
  if title == "" then title = unit.displayName end
  local detail = describePart(unit, title)
  local name = unit.from .. " - " .. title .. (detail ~= "" and " (" .. detail .. ")" or "")
  return {part = unit.id, name = name, unit = unit}
end

-- The weakest first. gain is an estimate, see index/boostGain.lua.
local function sortByGain(options)
  table.sort(options, function(a, b)
    local gainA, gainB = a.unit.gain or 0, b.unit.gain or 0
    if gainA ~= gainB then return gainA < gainB end
    if a.name ~= b.name then return a.name < b.name end
    return a.part < b.part
  end)
end

local function newRow(kit)
  local options = {}
  for _, unit in ipairs(simpleTune_catalog.getBoostUnits(kit.kind)) do table.insert(options, newOption(unit, kit.kind)) end
  sortByGain(options)
  table.insert(options, 1, noneOption)
  return {
    path = "simpleTune:" .. kit.category, label = kit.label, category = kit.category, order = kit.order, kinds = {},
    source = "kit", kind = kit.kind, options = options, chosen = "", chosenName = noneOption.name
  }
end

local function getFitted(vehicleId)
  if not fitted or fitted.vehicleId ~= vehicleId then
    local ok, entry = pcall(vehicleConfig.getEntry, vehicleId)
    fitted = {vehicleId = vehicleId, kits = ok and type(entry.kits) == "table" and entry.kits or {}}
  end
  return fitted.kits
end

local function findName(row, id)
  for _, option in ipairs(row.options) do
    if option.part == id then return option.name end
  end
end

-- Sets what each row shows as chosen. Only does work when something has changed.
local function refresh(vehicleId)
  local wanted, results = getFitted(vehicleId), simpleTune_swapper.getKits(vehicleId)
  for _, row in ipairs(rows) do
    local kit, result = wanted[row.kind], results[row.kind]
    local id = type(kit) == "table" and type(kit.id) == "string" and kit.id or ""
    if row.chosen ~= id or row.result ~= result then
      row.chosen, row.result = id, result
      row.chosenName = id == "" and noneOption.name or findName(row, id) or type(kit.name) == "string" and kit.name or id
      if result and not result.applied then row.chosenName = row.chosenName .. " (could not be fitted)" end
    end
  end
end

-- slots: the engine part rows. Returns the list to show; nothing is created per frame.
function M.addTo(slots)
  local vehicleId = simpleTune_bridge.getState().vehicleId
  if not vehicleId or simpleTune_catalog.getStatus() ~= "ready" then return slots end
  if not rows then
    rows = {}
    for i, kit in ipairs(kits) do rows[i] = newRow(kit) end
  end
  if source ~= slots then
    source, shown = slots, {}
    for _, slot in ipairs(slots) do table.insert(shown, slot) end
    for _, row in ipairs(rows) do table.insert(shown, row) end
    slotReader.sort(shown)
  end
  refresh(vehicleId)
  return shown
end

function M.isKitRow(slot)
  return slot.source == "kit"
end

-- The player picked an option in a kit row. The vehicle is rebuilt in place.
function M.pick(row, option)
  local vehicleId = simpleTune_bridge.getState().vehicleId
  local ok, err = pcall(function()
    local entry = vehicleConfig.getEntry(vehicleId)
    local chosen = type(entry.kits) == "table" and entry.kits or {}
    local unit = option.unit
    chosen[row.kind] = unit and {id = unit.id, folder = unit.folder, part = unit.part, name = option.name, mod = unit.mod} or nil
    entry.kits = next(chosen) ~= nil and chosen or nil
    simpleTune_parts.noteChange(row.label .. " - " .. option.name)
    vehicleConfig.save(vehicleId, entry)
  end)
  if not ok then log("E", logTag, "Could not change the " .. row.label .. ": " .. tostring(err)) end
end

-- The kits of the current car as stored in its config, for saved builds. A copy, or nil.
function M.getCurrent()
  local vehicleId = simpleTune_bridge.getState().vehicleId
  local current = vehicleId and getFitted(vehicleId)
  return current and next(current) ~= nil and deepcopy(current) or nil
end

function M.onSimpleTuneEngineReady()
  fitted = nil
end

function M.onSimpleTuneCatalogChanged()
  rows, source = nil, nil
end

return M
