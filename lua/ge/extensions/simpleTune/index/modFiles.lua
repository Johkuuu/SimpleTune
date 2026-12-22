-- SimpleTune: tells the game's own files from the files of other mods.
-- Responsibility: which mod a file comes from, and a key that changes whenever the
-- installed mods do, so that the parts index knows what to read again.

local M = {}

local looseName = "User folder" -- files in the user folder that belong to no mod

local function getMods()
  local ok, mods = pcall(function() return core_modmanager.getMods() end)
  return ok and type(mods) == "table" and mods or {}
end

local function describeStat(stat)
  return type(stat) == "table" and tostring(stat.modtime) .. ":" .. tostring(stat.filesize) or "?"
end

-- The title from the mod repository if there is one, otherwise the mod's file name.
local function getTitle(name, mod)
  local title = type(mod.modData) == "table" and mod.modData.title
  return type(title) == "string" and title ~= "" and title or name
end

-- The files of an unpacked mod can change without the folder's own date changing.
local function describeUnpacked(mod)
  local newest, files = 0, FS:findFiles(mod.unpackedPath .. "vehicles/", "*.jbeam", -1, true, false)
  for _, filename in ipairs(files) do
    local stat = FS:stat(filename)
    newest = math.max(newest, type(stat) == "table" and tonumber(stat.modtime) or 0)
  end
  return #files .. ":" .. newest
end

-- A text that names every active mod and its version on disk.
function M.getKey()
  local list = {}
  for name, mod in pairs(getMods()) do
    if type(mod) == "table" and mod.active then
      local ok, description = pcall(function()
        return type(mod.unpackedPath) == "string" and describeUnpacked(mod) or describeStat(mod.stat)
      end)
      table.insert(list, tostring(name) .. "=" .. (ok and description or "?"))
    end
  end
  table.sort(list)
  return table.concat(list, "|")
end

-- Returns a function: filename -> stamp, mod title. The stamp changes when the file does.
-- The title is nil for the game's own files. Make a new one for each scan.
function M.newLookup()
  local gamePath, userPath = FS:getGamePath():gsub("\\", "/"), FS:getUserPath():gsub("\\", "/")
  local archives, folders = {}, {}
  for name, mod in pairs(getMods()) do
    if type(mod) == "table" and type(mod.fullpath) == "string" then
      if type(mod.unpackedPath) == "string" then
        folders[mod.unpackedPath:lower()] = getTitle(name, mod)
      else
        archives[mod.fullpath:lower()] = {title = getTitle(name, mod), stamp = mod.fullpath .. "@" .. describeStat(mod.stat)}
      end
    end
  end

  return function(filename)
    local realPath = FS:getFileRealPath(filename):gsub("\\", "/")
    if realPath:sub(1, #gamePath) == gamePath then return "game" end
    local path = realPath:sub(1, #userPath) == userPath and "/" .. realPath:sub(#userPath + 1):gsub("^/+", "") or realPath
    local lowerPath = path:lower()
    local archivePath = lowerPath:match("^(.-%.zip)")
    local archive = archivePath and archives[archivePath]
    if archive then return archive.stamp, archive.title end
    local folder = lowerPath:match("^/mods/unpacked/[^/]+/")
    return path .. "@" .. describeStat(FS:stat(filename)), folder and (folders[folder] or folder:match("([^/]+)/$")) or looseName
  end
end

return M
