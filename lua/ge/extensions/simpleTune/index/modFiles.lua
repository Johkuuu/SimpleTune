-- SimpleTune: tells the game's own files from the files of other mods.
-- Responsibility: which mod a file comes from, and two keys that tell the parts index what
-- to read again: one changes whenever the installed mods do, the other whenever a loose
-- vehicle file does.

local M = {}

local logTag = "simpleTune"
local vehiclesFolder = "/vehicles/"
local looseName = "User folder" -- files in the user folder that belong to no mod
local unknownLooseKey = "?" -- the loose files could not be listed, so they are not watched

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

local function isSamePath(a, b)
  return a:gsub("\\", "/"):lower() == b:gsub("\\", "/"):lower()
end

-- Does the user folder itself hold this folder? Most vehicle folders only exist in the
-- game's files or in a mod.
local function isInUserFolder(folder, userPath)
  for _, root in ipairs(FS:findOverrides(folder .. "/") or {}) do
    if type(root) == "string" and isSamePath(root, userPath) then return true end
  end
  return false
end

-- The file's path inside the user folder, nil if it comes from the game, from a mod's
-- archive or from an unpacked mod (those are covered by getKey).
local function getLoosePath(filename, userPath)
  local realPath = FS:getFileRealPath(filename):gsub("\\", "/")
  if not isSamePath(realPath:sub(1, #userPath), userPath) then return nil end
  local path = "/" .. realPath:sub(#userPath + 1):gsub("^/+", "")
  local lowerPath = path:lower()
  if lowerPath:find(".zip/", 1, true) or lowerPath:find("^/mods/") then return nil end
  return path
end

local function listLooseFiles(job)
  local userPath = FS:getUserPath():gsub("\\", "/")
  local list = {}
  for _, folder in ipairs(FS:directoryList(vehiclesFolder, false, true)) do
    if isInUserFolder(folder, userPath) then
      for _, filename in ipairs(FS:findFiles(folder .. "/", "*.jbeam", -1, false, false)) do
        local path = getLoosePath(filename, userPath)
        if path then table.insert(list, path .. "@" .. describeStat(FS:stat(filename))) end
        job.yield()
      end
    end
    job.yield()
  end
  table.sort(list)
  return table.concat(list, "|")
end

-- A text that names every loose vehicle file: a jbeam file the player has put straight into
-- the user folder's /vehicles/, outside any mod. It holds each file's path in the user
-- folder, its date and its size, so it changes when one is added, edited or deleted.
-- No file is opened. Asking the game where a file comes from still takes about half a
-- millisecond, so this must run inside a core_jobsystem job, and only the vehicle folders
-- that exist in the user folder are looked into.
function M.getLooseKey(job)
  local ok, key = pcall(listLooseFiles, job)
  if ok then return key end
  log("W", logTag, "Could not list the loose vehicle files: " .. tostring(key))
  return unknownLooseKey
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

  local function isInside(path, folder) return path:sub(1, #folder) == folder end
  local isUserInGame = isInside(userPath, gamePath) -- a player can have the user folder there

  return function(filename)
    local realPath = FS:getFileRealPath(filename):gsub("\\", "/")
    local isUserFile = isInside(realPath, userPath)
    if isInside(realPath, gamePath) and not (isUserInGame and isUserFile) then return "game" end
    local path = isUserFile and "/" .. realPath:sub(#userPath + 1):gsub("^/+", "") or realPath
    local lowerPath = path:lower()
    local archivePath = lowerPath:match("^(.-%.zip)")
    local archive = archivePath and archives[archivePath]
    if archive then return archive.stamp, archive.title end
    local folder = lowerPath:match("^/mods/unpacked/[^/]+/")
    return path .. "@" .. describeStat(FS:stat(filename)), folder and (folders[folder] or folder:match("([^/]+)/$")) or looseName
  end
end

return M
