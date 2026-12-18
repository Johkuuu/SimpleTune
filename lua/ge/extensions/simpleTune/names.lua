-- SimpleTune: turns names from the game's files into readable text.

local M = {}

-- A name can be plain text, a translation key such as "vehiclesData.covet.Name",
-- or a translation entry: {txt = ..., ctx = ...}
function M.translate(name)
  if type(name) == "string" then return _tr(name, name) end
  if type(name) ~= "table" then return nil end
  if not name.txt then return nil end
  return name.ctx and core_locales.contextTranslate(name.txt, name.ctx) or _tr(name.txt)
end

return M
