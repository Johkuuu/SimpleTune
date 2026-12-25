-- SimpleTune: finds the entries of the catalog that match what the player types, and says
-- why there are none. Used by the lists of the swap pages, see catalogTable.lua.

local M = {}

-- What the words are looked for in. The id is the game's own name of the folder and the
-- part, which can say more than the texts on show: the engines that all ETKs share come
-- from "Shared" and are called "3.0L I6 Engine", but their id begins with "common/etk_engine".
local function getText(entry, moreWords)
  return table.concat({entry.from, entry.displayName, entry.mod or "", entry.id, moreWords or ""}, " "):lower()
end

local function hasEveryWord(text, words)
  for _, word in ipairs(words) do
    if not text:find(word, 1, true) then return false end
  end
  return true
end

-- hidden: how many entries match, but are left out by the switches
local function explainNone(words, hidden, needsTraffic, needsMods)
  local text = words[1] and 'Nothing here matches "' .. table.concat(words, " ") .. '".' or "There is nothing to show."
  if hidden > 0 then
    local switches = needsTraffic and needsMods and "Traffic and Mods" or needsTraffic and "Traffic" or "Mods"
    return string.format("%s Turn on %s to see %s.", text, switches, hidden == 1 and "the one that is hidden" or "the " .. hidden .. " that are hidden")
  end
  if words[2] then return text .. " Try fewer words: an entry has to have all of them, in any order." end
  return words[1] and text .. " Try a shorter word, or the name of a vehicle." or text
end

-- options: search                 the text as it was typed. Its words can stand in any order
--          showTraffic, showMods  whether these entries are listed too
--          getMoreWords           (entry) -> more text it can be found by, may be left out
-- Returns the entries to list, and if there are none, a text that says why.
function M.find(entries, options)
  local words, found = {}, {}
  local hidden, needsTraffic, needsMods = 0, false, false
  for word in options.search:lower():gmatch("%S+") do table.insert(words, word) end
  for _, entry in ipairs(entries) do
    if not entry.isDuplicate and hasEveryWord(getText(entry, options.getMoreWords and options.getMoreWords(entry)), words) then
      local lacksTraffic, lacksMods = entry.isTraffic and not options.showTraffic, entry.mod and not options.showMods
      if lacksTraffic or lacksMods then
        hidden = hidden + 1
        needsTraffic, needsMods = needsTraffic or lacksTraffic, needsMods or lacksMods
      else
        table.insert(found, entry)
      end
    end
  end
  if found[1] then return found end
  return found, explainNone(words, hidden, needsTraffic, needsMods)
end

return M
