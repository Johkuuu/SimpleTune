-- SimpleTune: the buttons that copy a saved build as a code and add one from a code.
-- The code itself is up to share/buildCode.lua. Only the clipboard is used: a code is too
-- long to type.

local M = {}

local ffi = require("ffi")
local im = ui_imgui
local buildCode = require("simpleTune/share/buildCode")
local missingParts = require("simpleTune/parts/missingParts")
local partLines = require("simpleTune/share/partLines")
local plainBuild = require("simpleTune/share/plainBuild")
local texts = require("simpleTune/ui/partInfo").presetsTab
local widgets = require("simpleTune/ui/widgets")

local logTag = "simpleTune"

local message, messageKind -- about the last click. Kind: nil, "warning" or "error"

local function setMessage(text, kind)
  message, messageKind = text, kind
end

-- "Drift build" -> "Drift build (2)" if there is one already, so that a code never
-- replaces a build of the player's own.
local function getFreeName(name)
  local result, number = name, 1
  while simpleTune_setups.exists(result) do
    number = number + 1
    local suffix = " (" .. number .. ")"
    result = plainBuild.shorten(name, #suffix) .. suffix
  end
  return result
end

-- Nil if there is no text on the clipboard. The game's own getClipboard gives nothing
-- while another window is in use, this one always works.
local function readClipboard()
  local text = im.GetClipboardText()
  return text ~= nil and ffi.string(text) or nil
end

function M.copy(setup)
  local code = buildCode.fromSetup(setup)
  local ok, err = pcall(function() if code then im.SetClipboardText(code) end end)
  if not ok then log("E", logTag, "Could not use the clipboard: " .. tostring(err)) end
  if not code or not ok then return setMessage("The code could not be made. See the console for details.", "error") end
  setMessage(string.format("The code of \"%s\" is on the clipboard (%d characters). Paste it into a message to share the build.",
    setup.name, #code))
end

function M.paste()
  local ok, text = pcall(readClipboard)
  local setup, problem = buildCode.toSetup(ok and text or nil)
  if not setup then return setMessage(problem, "error") end
  local build = setup.build
  build.details = partLines.make(build)
  local name = getFreeName(setup.name)
  if not simpleTune_setups.save(name, setup.engine, setup.settings, build) then
    return setMessage("The build could not be saved. See the console for details.", "error")
  end
  log("I", logTag, "Added a build from a code, made with " .. build.model)
  local added = string.format("Added \"%s\", made with %s. ", name, build.vehicleName)
  local missing = missingParts.findEngine(build) or missingParts.findGearbox(build) or missingParts.findKit(build)
  setMessage(added .. (missing or "Press Load to fit it."), missing and "warning")
end

-- Setups from before version 0.8.0 have no build to share.
function M.drawCopyButton(setup)
  if widgets.button("Share", setup.build ~= nil) then M.copy(setup) end
end

function M.drawPaste()
  if widgets.button("Paste build code", true) then M.paste() end
  widgets.info(texts.paste)
  if not message then return end
  if messageKind then widgets.status(messageKind, nil, message) else widgets.mutedText(message) end
end

return M
