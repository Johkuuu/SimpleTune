-- SimpleTune: decides which folder and part names the mod is willing to use.
-- They come from the files of any mod and from car configs, which can be edited by
-- hand, and a path is made from the folder name.

local M = {}

local longestName = 200

local function isUsable(name)
  return type(name) == "string" and name ~= "" and #name <= longestName and not name:find("[%c/\\]")
end

function M.isFolder(name)
  return isUsable(name) and name ~= "." and not name:find("..", 1, true) and not name:find('[:%*%?"<>|]')
end

-- A part name is only looked up in a list. A "/" would break the paths of its slots.
M.isPart = isUsable

-- request: a wanted engine, gearbox or kit from a car's config, which can be edited by hand.
function M.isRequest(request)
  return type(request) == "table" and M.isFolder(request.folder) and M.isPart(request.part)
end

return M
