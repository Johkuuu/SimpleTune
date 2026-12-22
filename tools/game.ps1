# SimpleTune: drives a running game from the command line, for testing without the screen.
# Responsibility: start or stop the game and call the tools of the game's own MCP server
# (lua/ge/extensions/mcp in the game folder), which listens on this PC only.
# Developer tool: it is not part of the mod and is never packed into simple_tune.zip.
# Always finish with "stop" or "off", so that the server does not stay on for normal play.
#
# Usage, from PowerShell:  & tools\game.ps1 <command> [argument]
# (Called with "powershell -File", quotes inside an argument get lost: use the form above.)
#   start [WxH]      start the game with the MCP server on, muted, in a window on the second
#                    monitor (default 1600x900), wait until it answers
#   stop             switch the MCP server off again, close the game and put the player's own
#                    display, graphics and volume settings back (also after a game that has crashed)
#   off              switch the MCP server off, leave the game running
#   status           is the game up, which SimpleTune version, which car
#   lua <code>       run GE Lua, print the returned value
#   file <path>      run a GE Lua file (path inside the user folder, e.g. st_dev/test.lua)
#   vlua <code>      run Lua in the player's car, print the returned value
#   vfile <path>     the same, the code read from a file (a real path on this PC)
#   reload           reload GE Lua (Ctrl+L), wait until SimpleTune is back
#   reloadcar        reload the player's car (Ctrl+R), wait until its engine is reported
#   logs             log lines since the last call that are errors, warnings or SimpleTune's
#   level [name]     start freeroam on a level (default smallgrid), wait for the car
#   shot             copy the game window from the screen (shows the SimpleTune window), print the file path
#   window [WxH]     show the game in a window of this size (default 1600x900)
#   borderless, fullscreen   the other two window forms, also on the second monitor. Windows gives
#                    real exclusive fullscreen only to the program in use, so it fills the screen without it
#   quality <name>   Lowest, Low, Normal, High, Ultra, or "own" for the player's own settings
#   views            every window form, several window sizes and quality presets in turn, a "shot" of each
#   gameshot         the game's own screenshot (no ImGui windows, works while the game is covered)
#   tab <id>         open the SimpleTune window on the page with this tab id ("close" closes it)
#   tools            list every tool the game offers
#   call <tool> [json]   call any tool with JSON arguments

param(
  [Parameter(Position = 0)][string]$Command = "status",
  [Parameter(Position = 1)][string]$Argument = "",
  [Parameter(Position = 2)][string]$Extra = "",
  [int]$Port = 29292
)

$ErrorActionPreference = "Stop"
$gameExe = "D:\SteamLibrary\steamapps\common\BeamNG.drive\Bin64\BeamNG.drive.x64.exe"
$url = "http://127.0.0.1:$Port/mcp"
$script:requestId = 0
. (Join-Path $PSScriptRoot "gameWindow.ps1")

function Send-Rpc([string]$method, $params) {
  $script:requestId++
  $body = @{ jsonrpc = "2.0"; id = $script:requestId; method = $method; params = $params } |
    ConvertTo-Json -Depth 20 -Compress
  # Windows PowerShell writes ' < > & as \u00XX, which the game's JSON reader does not understand.
  $body = [regex]::Replace($body, '(?<!\\)((?:\\\\)*)\\u00(27|3c|3e|26)', {
    param($match) $match.Groups[1].Value + [string][char][Convert]::ToInt32($match.Groups[2].Value, 16)
  }, "IgnoreCase")
  $bytes = [System.Text.Encoding]::UTF8.GetBytes($body)
  $response = Invoke-RestMethod -Uri $url -Method Post -ContentType "application/json" -Body $bytes -TimeoutSec 30
  if ($response.error) { throw "MCP error: $($response.error.message)" }
  return $response.result
}

# Returns the tool's text. A tool that reports an error stops the script.
function Invoke-Tool([string]$name, $arguments = @{}) {
  $result = Send-Rpc "tools/call" @{ name = $name; arguments = $arguments }
  $text = ($result.content | ForEach-Object { $_.text }) -join "`n"
  if ($result.isError) {
    throw "Tool $name failed: $text"
  }
  return $text
}

function Invoke-Lua([string]$code) { return Invoke-Tool "run_lua" @{ code = $code } }

function Test-Server {
  try { Send-Rpc "ping" @{} | Out-Null; return $true } catch { return $false }
}

# Runs the Lua condition until it returns "true". Returns false when the time runs out.
function Wait-Lua([string]$condition, [int]$seconds) {
  $deadline = (Get-Date).AddSeconds($seconds)
  while ((Get-Date) -lt $deadline) {
    try { if ((Invoke-Lua "return tostring($condition)") -eq "true") { return $true } } catch { }
    Start-Sleep -Milliseconds 500
  }
  return $false
}

# The MCP tool returns the previous run's result, so the result is read from where it stores them.
function Invoke-VehicleLua([string]$code) {
  Invoke-Lua "require('mcp/shared').asyncResults.vehLua = nil" | Out-Null
  Invoke-Tool "run_lua_vehicle" @{ code = $code } | Out-Null
  $read = "local r = require('mcp/shared').asyncResults.vehLua return r and next(r) and jsonEncode(r) or ''"
  for ($try = 0; $try -lt 40; $try++) {
    Start-Sleep -Milliseconds 250
    $text = Invoke-Lua $read
    if ($text -ne "") { return $text }
  }
  throw "The car did not answer within 10 seconds."
}

# "-enablemcp" saves the setting, so the server would also run when the game is started
# normally. It accepts any local request and can run Lua, so it is switched off after testing.
function Disable-Server {
  if (-not (Test-Server)) { return }
  try { Invoke-Lua "settings.setState({enableMcp = false})" | Out-Null } catch { } # the answer is lost as the server goes down
  Start-Sleep -Seconds 1
  if (Test-Server) { throw "The MCP server is still answering. Turn it off in the game's settings." }
}

# "1280x720" -> 1280, 720
function Read-Size([string]$text) {
  if (-not $text) { return 1600, 900 }
  if ($text -notmatch '^(\d{3,4})x(\d{3,4})$') { throw "Give the size as WIDTHxHEIGHT, for example 1280x720." }
  return [int]$Matches[1], [int]$Matches[2]
}

function Set-Quality([string]$name) {
  if ($name -eq "own") {
    # The game leaves settings that are at their default out of the file, so those are set to it.
    Invoke-Lua @"
local own = deepcopy(settings.impl.defaultValues)
tableMerge(own, jsonReadFile('st_dev/playerDisplay/settings.json'))
for key in pairs(own) do
  local isQuality = (key:find('^Graphic') and not key:find('^GraphicDisplay')) or key:find('^PostFX')
    or key == 'SkipGenerateLicencePlate' or key == 'vehicleShadowEnabled' or key == 'lastSplitCastersEnabled'
  if not isQuality then own[key] = nil end
end
settings.setState(own)
"@ | Out-Null
  } elseif (@("Lowest", "Low", "Normal", "High", "Ultra") -contains $name) {
    Invoke-Lua "settings.setState({GraphicOverallQuality = '$name'})" | Out-Null
  } else { throw "No quality named $name. Use Lowest, Low, Normal, High, Ultra or own." }
  Start-Sleep -Seconds 2
}

switch ($Command) {
  "start" {
    if (-not (Test-Server)) {
      if (Get-Process "BeamNG.drive.x64" -ErrorAction SilentlyContinue) {
        throw "The game is running without its MCP server. Close the game and run start again."
      }
      $width, $height = Read-Size $Argument
      Set-TestDisplay $width $height
      Start-Process $gameExe -ArgumentList "-enablemcp" -WorkingDirectory (Split-Path (Split-Path $gameExe))
      $deadline = (Get-Date).AddSeconds(120)
      while (-not (Test-Server)) {
        if ((Get-Date) -gt $deadline) { throw "The game did not answer on $url within 120 seconds." }
        # The game makes its window before it reads the settings, so it is watched from the start.
        $window = Get-GameWindow
        if ($window -ne [IntPtr]::Zero -and -not (Test-OnTestScreen $window)) { Move-ToTestScreen $window }
        Start-Sleep -Milliseconds 250
      }
      Set-GameDisplay "Window" $width $height
    }
    Write-Host "Game is up on $url, $(Get-DisplayText)"
  }
  "off" {
    Disable-Server
    Write-Host "MCP server is off and will stay off until the next start."
  }
  "stop" {
    Disable-Server
    $game = Get-Process "BeamNG.drive.x64" -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 }
    if (-not $game) { Restore-PlayerDisplay; Write-Host "The game is not running."; break }
    $game | ForEach-Object { $_.CloseMainWindow() | Out-Null }
    $game | Wait-Process -Timeout 60 -ErrorAction SilentlyContinue
    Restore-PlayerDisplay
    Write-Host "Game closed."
  }
  "status" {
    if (-not (Test-Server)) { throw "No answer on $url. Run: game.ps1 start" }
    Invoke-Lua @"
local vehicle = be:getPlayerVehicle(0)
local state = simpleTune_bridge and simpleTune_bridge.getState() or {}
return jsonEncode({
  simpleTune = simpleTune and simpleTune.version or "not loaded",
  level = getCurrentLevelIdentifier() or "none",
  vehicle = vehicle and vehicle.JBeam or "none",
  engine = state.info and (state.info.displayName or "none") or "not reported",
})
"@
  }
  "lua" { Invoke-Lua $Argument }
  "file" { Invoke-Tool "load_file" @{ path = $Argument } }
  "vlua" { Invoke-VehicleLua $Argument }
  "vfile" { Invoke-VehicleLua (Get-Content -Raw $Argument) }
  "reload" {
    Invoke-Tool "reload_lua" | Out-Null
    Start-Sleep -Seconds 2
    if (-not (Wait-Lua "simpleTune ~= nil and simpleTune_bridge ~= nil" 90)) { throw "SimpleTune did not come back within 90 seconds." }
    Write-Host ("GE Lua reloaded, SimpleTune " + (Invoke-Lua "return simpleTune.version"))
  }
  "reloadcar" {
    # The bridge makes a new info table for the rebuilt car, so a changed table means it is ready.
    Invoke-Lua "rawset(_G, 'simpleTuneDevOldInfo', simpleTune_bridge.getState().info) core_vehicle_manager.reloadVehicle(0)" | Out-Null
    $rebuilt = "(function() local i = simpleTune_bridge.getState().info return i ~= nil and i ~= rawget(_G, 'simpleTuneDevOldInfo') end)()"
    if (-not (Wait-Lua $rebuilt 60)) { throw "The car did not report its engine within 60 seconds." }
    Write-Host "Car reloaded."
  }
  "logs" {
    $pattern = if ($Argument) { $Argument } else { "\|E\||\|W\||simpleTune" }
    (Invoke-Tool "get_logs" @{ lines = 400 }) -split "`r?`n" | Where-Object { $_ -match $pattern }
  }
  "shot" { Write-Host (Save-WindowShot) }
  "window" {
    $width, $height = Read-Size $Argument
    Set-GameDisplay "Window" $width $height
    Get-DisplayText
  }
  "borderless" { Set-GameDisplay "Borderless"; Get-DisplayText }
  "fullscreen" { Set-GameDisplay "Fullscreen"; Get-DisplayText }
  "quality" { Set-Quality $Argument; Get-DisplayText }
  "views" {
    try {
      foreach ($size in "1280x720", "800x600", "1024x768", "900x960", "1900x700") {
        $width, $height = Read-Size $size
        Set-GameDisplay "Window" $width $height
        Write-Host "$(Get-DisplayText): $(Save-WindowShot)"
      }
      foreach ($mode in "Borderless", "Fullscreen") {
        Set-GameDisplay $mode
        Write-Host "$(Get-DisplayText): $(Save-WindowShot)"
      }
      Set-GameDisplay "Window" 1600 900
      foreach ($quality in "Lowest", "Normal", "Ultra") {
        Set-Quality $quality
        Write-Host "$(Get-DisplayText): $(Save-WindowShot)"
      }
    } finally {
      Set-GameDisplay "Window" 1600 900
      Set-Quality "own"
    }
  }
  "gameshot" {
    $path = Invoke-Tool "screenshot" @{ jpg = $true }
    for ($try = 0; $try -lt 40 -and -not (Test-Path $path); $try++) { Start-Sleep -Milliseconds 250 }
    Write-Host $path
  }
  "level" {
    $name = if ($Argument) { $Argument } else { "smallgrid" }
    if ((Invoke-Lua "return tostring(freeroam_freeroam.startFreeroamByName('$name'))") -ne "true") { throw "No level named $name." }
    Start-Sleep -Seconds 3
    $inLevel = "getCurrentLevelIdentifier() == '$name' and not core_gamestate.loading() and simpleTune_bridge.getState().info ~= nil"
    if (-not (Wait-Lua $inLevel 180)) { throw "Level $name did not load within 180 seconds." }
    Invoke-Tool "set_ui_state" @{ route = "play" } | Out-Null # leaves the main menu, which would hide the SimpleTune window
    Write-Host "Freeroam on $name."
  }
  "tab" {
    if ($Argument -eq "close") {
      Invoke-Lua "if simpleTune_ui_mainWindow.onSerialize().open then simpleTune_ui_mainWindow.onSimpleTuneToggle() end return 'closed'"
    } else {
      # onDeserialized is how the window restores its page after a Lua reload, so it also opens one here.
      Invoke-Lua "simpleTune_ui_mainWindow.onDeserialized({open = true, tab = '$Argument'}) return jsonEncode(simpleTune_ui_mainWindow.onSerialize())"
    }
  }
  "tools" {
    (Send-Rpc "tools/list" @{}).tools | Sort-Object name | ForEach-Object { "{0}: {1}" -f $_.name, $_.description }
  }
  "call" {
    $arguments = @{}
    if ($Extra) { $arguments = ConvertFrom-Json $Extra }
    Invoke-Tool $Argument $arguments
  }
  default { throw "Unknown command: $Command. See the top of this file." }
}
