-- SimpleTune: recognizes the slots that hold engine parts, using the parts index.

local M = {}

-- Also the order on screen. A slot that takes several kinds counts as the first one.
local categories = {"supercharger", "turbocharger", "intake", "ecu", "internals", "exhaust", "cooling", "oilpan", "nitrous"}

local function getFolders(ioCtx)
  local folders = {}
  for _, directory in ipairs(ioCtx.preloadedDirs) do
    table.insert(folders, directory:match("/vehicles/([^/]+)/"))
  end
  return folders
end

local function findCategory(folders, partName)
  for _, folder in ipairs(folders) do
    local category = simpleTune_catalog.getPartCategory(folder, partName)
    if category then return category end
  end
end

-- Returns a function for slotReader.read. accepts(category) decides which slots are wanted.
function M.newClassifier(ioCtx, accepts)
  local folders = getFolders(ioCtx)
  return function(_, partNames)
    local kinds = {}
    for _, partName in ipairs(partNames) do
      local category = findCategory(folders, partName)
      if category then kinds[category] = true end
    end
    for order, category in ipairs(categories) do
      if kinds[category] then
        return accepts(category) and {category = category, order = order, kinds = kinds} or nil
      end
    end
  end
end

return M
