# SimpleTune: drives a running game from the command line, for testing without the screen.
# Responsibility: start or stop the game and call the tools of the game's own MCP server
# (lua/ge/extensions/mcp in the game folder), which listens on this PC only.
# Developer tool: it is not part of the mod and is never packed into simple_tune.zip.
# Always finish with "stop" or "off", so that the server does not stay on for normal play.
#
# Usage, from PowerShell:  & tools\game.ps1 <command> [argument]
# (Called with "powershell -File", quotes inside an argument get lost: use the form above.)
#   start [WxH]      start the game with the MCP server on, wait until it answers and minimize it. While
#                    it starts, its window (default 1600x900) is on the second monitor for some
#                    seconds. The game's sound is on, but muted in Windows' volume mixer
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
#   deploy [branch]  bring the mod folder to the newest pushed commit of a branch (default main) and
#                    reload what changed, if the game is up. Changes made by hand are kept aside first
#   test [names]     run test files from tools/tests in the game (default: smoke), print what passed
#                    and failed and put the pictures the tests asked for on one sheet. "gearbox:us_semi"
#                    runs only the tests of that file that have the text in their name
#   logs [pattern]   SimpleTune's log lines since the last call, or those that match a pattern ("\|E\|" = errors)
#   level [name]     start freeroam on a level (default smallgrid), wait for the car
#   shot             picture of the game window with the SimpleTune window, print the file path. The
#                    minimized game is shown for a moment behind the other windows
#   window [WxH]     put the game in a window of this size (default 1600x900)
#   borderless, fullscreen   the other two window forms, also on the second monitor. Windows gives
#                    real exclusive fullscreen only to the program in use, so it fills the screen without it.
#                    After each of the three the game is minimized again
#   quality <name>   Lowest, Low, Normal, High, Ultra, or "own" for the player's own settings
#   views            every window form, several window sizes and quality presets in turn, a "shot" of each
#                    and all of them on one sheet
#   show, hide       keep the game on show on the second monitor behind the other windows, or minimized again
#   gameshot         the game's own screenshot (no ImGui windows, works while the game is minimized)
#   snow <on|off>    the mod Snow Anywhere, if the player has it. "start" switches it off, "stop" puts the
#                    player's own setting back. Test with snow once per feature, to see that both mods get along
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
. (Join-Path $PSScriptRoot "gameSound.ps1")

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
    Start-Sleep -Milliseconds 150
  }
  return $false
}

# The MCP tool returns the previous run's result, so the result is read from where it stores them.
function Invoke-VehicleLua([string]$code) {
  Invoke-Lua "require('mcp/shared').asyncResults.vehLua = nil" | Out-Null
  Invoke-Tool "run_lua_vehicle" @{ code = $code } | Out-Null
  $read = "local r = require('mcp/shared').asyncResults.vehLua return r and next(r) and jsonEncode(r) or ''"
  for ($try = 0; $try -lt 200; $try++) {
    Start-Sleep -Milliseconds 50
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

# The folder this script is in, as the game sees it: relative to the user folder.
function Get-GamePath([string]$path) {
  $full = [System.IO.Path]::GetFullPath($path)
  if (-not $full.StartsWith($userFolder, "OrdinalIgnoreCase")) { throw "$full is not inside the game's user folder." }
  return $full.Substring($userFolder.Length).Replace("\", "/")
}

# Runs test files in the game (see testKit.lua) and takes the pictures they ask for.
function Invoke-Tests([string[]]$names) {
  $files = foreach ($name in $names) {
    $fileName, $filter = $name -split ":", 2
    $file = Join-Path $PSScriptRoot "tests\$fileName.lua"
    if (-not (Test-Path $file)) { throw "No test file $file." }
    "{path = '" + (Get-GamePath $file) + "', filter = '" + ($filter -replace "['\\]", "") + "'}"
  }
  $kit = Get-GamePath (Join-Path $PSScriptRoot "testKit.lua")
  Invoke-Lua "assert(loadstring(readFile('$kit'), '@testKit.lua'))().start({$($files -join ', ')})" | Out-Null
  $shots = @()
  $quiet = 0
  $printed = 0
  while ($true) {
    $state = Invoke-Lua "return simpleTuneTest.report()" | ConvertFrom-Json
    if ($state.shot) {
      $shots += @{ Path = Save-WindowShot; Label = $state.shot }
      Invoke-Lua "simpleTuneTest.shot = nil" | Out-Null
    }
    $results = @($state.results | Where-Object { $_ })
    for (; $printed -lt $results.Count; $printed++) {
      $result = $results[$printed]
      $failures = @($result.failed | Where-Object { $_ })
      $mark = if ($failures.Count) { "FAIL" } else { "ok  " }
      Write-Host ("{0} {1,5:n1} s  {2} ({3} checks)" -f $mark, $result.seconds, $result.name, $result.checks)
      $failures | ForEach-Object { Write-Host "       - $_" }
      $result.notes | Where-Object { $_ } | ForEach-Object { Write-Host "       . $_" }
    }
    if ($state.done) { break }
    $quiet = if ($quiet -and $lastRunning -eq $state.running) { $quiet + 1 } else { 1 }
    $lastRunning = $state.running
    if ($quiet -gt 3000) { throw "The test '$lastRunning' has been running for more than 10 minutes." }
    Start-Sleep -Milliseconds 200
  }
  $trouble = @($state.log | Where-Object { $_ })
  $trouble | ForEach-Object { Write-Host "LOG  $_" }
  if ($shots.Count) { Write-Host "Pictures: $(Save-Sheet $shots)" }
  $failedCount = @($results | Where-Object { @($_.failed | Where-Object { $_ }).Count }).Count
  if ($failedCount -or $trouble.Count) { throw "$failedCount of $($results.Count) tests failed, $($trouble.Count) lines in the log." }
  Write-Host "All $($results.Count) tests passed, nothing in the log."
}

function Restart-GELua {
  Invoke-Tool "reload_lua" | Out-Null
  Start-Sleep -Milliseconds 700
  if (-not (Wait-Lua "simpleTune ~= nil and simpleTune_bridge ~= nil" 90)) { throw "SimpleTune did not come back within 90 seconds." }
  Write-Host ("GE Lua reloaded, SimpleTune " + (Invoke-Lua "return simpleTune.version"))
}

function Restart-Car {
  # The bridge makes a new info table for the rebuilt car, so a changed table means it is ready.
  Invoke-Lua "rawset(_G, 'simpleTuneDevOldInfo', simpleTune_bridge.getState().info) core_vehicle_manager.reloadVehicle(0)" | Out-Null
  $rebuilt = "(function() local i = simpleTune_bridge.getState().info return i ~= nil and i ~= rawget(_G, 'simpleTuneDevOldInfo') end)()"
  if (-not (Wait-Lua $rebuilt 60)) { throw "The car did not report its engine within 60 seconds." }
  Write-Host "Car reloaded."
}

# Runs git in the mod folder. Its progress text on the error stream is not an error.
function Invoke-Git {
  $ErrorActionPreference = "Continue"
  $output = & git -C $modFolder @args 2>&1 | ForEach-Object { "$_" }
  if ($LASTEXITCODE -ne 0) { throw "git $($args -join ' ') failed: $output" }
  return $output
}

# What is in the mod folder but in no commit of the branch is copied aside, never thrown away.
function Update-ModFolder([string]$branch) {
  Invoke-Git fetch -q origin $branch | Out-Null
  Invoke-Git add -A | Out-Null
  $before = Invoke-Git write-tree
  $known = Invoke-Git log -200 --format=%T FETCH_HEAD HEAD
  if ($known -notcontains $before) {
    $aside = Join-Path $userFolder ("st_dev\modFolder_" + (Get-Date -Format "yyyyMMdd_HHmmss") + ".patch")
    Invoke-Git diff --cached --binary "--output=$aside" HEAD | Out-Null
    Write-Host "The mod folder had changes of its own. They are kept in $aside"
  }
  Invoke-Git reset -q --hard FETCH_HEAD | Out-Null
  $changed = @(Invoke-Git diff --name-only $before "HEAD^{tree}" | Where-Object { $_ })
  Write-Host "Mod folder: $(Invoke-Git log -1 --format='%h %s'), $($changed.Count) files changed"
  if (-not (Test-Server)) { return }
  if ($changed -match '^(lua/ge|settings|scripts)/') { Restart-GELua }
  if ($changed -match '^lua/vehicle/') { Restart-Car }
}

switch ($Command) {
  "start" {
    if (-not (Test-Server)) {
      if (Get-Process "BeamNG.drive.x64" -ErrorAction SilentlyContinue) {
        throw "The game is running without its MCP server. Close the game and run start again."
      }
      $width, $height = Read-Size $Argument
      Set-TestDisplay $width $height
      # Start-Process can't start a program minimized without giving it the focus.
      $shell = New-Object -ComObject WScript.Shell
      $shell.CurrentDirectory = Split-Path (Split-Path $gameExe)
      $shell.Run("`"$gameExe`" -enablemcp", 7) | Out-Null # 7 = minimized without focus
      $deadline = (Get-Date).AddSeconds(120)
      while (-not (Test-Server)) {
        if ((Get-Date) -gt $deadline) { throw "The game did not answer on $url within 120 seconds." }
        # The game makes its window before it reads the settings, so it is watched from the start.
        $window = Get-GameWindow
        # It is too busy to be minimized before it answers.
        if ($window -ne [IntPtr]::Zero -and -not [SimpleTuneDev.Window]::IsIconic($window) -and -not (Test-OnTestScreen $window)) {
          Move-ToTestScreen $window
        }
        Start-Sleep -Milliseconds 100
      }
      Set-GameDisplay "Window" $width $height
      # The game's own UI stands still in a minimized game, so it gets the time to start.
      if (-not (Wait-Lua "extensions.ui_router.getState().currentRoute ~= nil" 60)) { throw "The game's UI did not start within 60 seconds." }
      Set-Minimized (Get-GameWindow)
      Start-SilentSound
      # Nobody plays the test game, so it need not slow down while another window is in use.
      Invoke-Lua "settings.setState({fpsLimitBackgroundEnabled = false})" | Out-Null
    }
    Write-Host "Game is up on $url, $(Get-DisplayText)"
  }
  "off" {
    Disable-Server
    Write-Host "MCP server is off and will stay off until the next start."
  }
  "stop" {
    Stop-SilentSound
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
  "reload" { Restart-GELua }
  "reloadcar" { Restart-Car }
  "deploy" { Update-ModFolder $(if ($Argument) { $Argument } else { "main" }) }
  "test" { Invoke-Tests $(if ($Argument) { $Argument -split "[ ,]+" } else { "smoke" }) }
  "logs" {
    $pattern = if ($Argument) { $Argument } else { "simpleTune" } # the game and other mods log hundreds of lines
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
    $shots = @()
    $wasMinimized = Show-Game
    try {
      foreach ($size in "1280x720", "800x600", "1024x768", "900x960", "1900x700") {
        $width, $height = Read-Size $size
        Set-GameDisplay "Window" $width $height
        $shots += @{ Path = Save-WindowShot; Label = Get-DisplayText }
      }
      foreach ($mode in "Borderless", "Fullscreen") {
        Set-GameDisplay $mode
        $shots += @{ Path = Save-WindowShot; Label = Get-DisplayText }
      }
      Set-GameDisplay "Window" 1600 900
      foreach ($quality in "Lowest", "Ultra") {
        Set-Quality $quality
        $shots += @{ Path = Save-WindowShot; Label = Get-DisplayText }
      }
    } finally {
      Set-GameDisplay "Window" 1600 900
      Set-Quality "own"
      Hide-Game $wasMinimized
    }
    $shots | ForEach-Object { Write-Host "$($_.Label): $($_.Path)" }
    Write-Host "All on one sheet: $(Save-Sheet $shots)"
  }
  "show" { Show-Game | Out-Null; Get-DisplayText }
  "hide" { Hide-Game $true }
  "gameshot" {
    $path = Invoke-Tool "screenshot" @{ jpg = $true }
    for ($try = 0; $try -lt 40 -and -not (Test-Path $path); $try++) { Start-Sleep -Milliseconds 250 }
    Write-Host $path
  }
  "level" {
    $name = if ($Argument) { $Argument } else { "smallgrid" }
    if ((Invoke-Lua "return tostring(freeroam_freeroam.startFreeroamByName('$name'))") -ne "true") { throw "No level named $name." }
    Start-Sleep -Seconds 3
    # Loading begins when the UI shows its loading screen, which it never does in a minimized game.
    if ([SimpleTuneDev.Window]::IsIconic((Get-GameWindow))) { Invoke-Lua "core_gamestate.loadingScreenActive()" | Out-Null }
    $inLevel = "getCurrentLevelIdentifier() == '$name' and not core_gamestate.loading() and simpleTune_bridge.getState().info ~= nil"
    if (-not (Wait-Lua $inLevel 180)) { throw "Level $name did not load within 180 seconds." }
    Invoke-Tool "set_ui_state" @{ route = "play" } | Out-Null # leaves the main menu, which would hide the SimpleTune window
    $wasMinimized = Show-Game
    if ($wasMinimized) { Start-Sleep -Seconds 3 } # the UI takes its loading screen away, or it would be on the first picture
    Hide-Game $wasMinimized
    Write-Host "Freeroam on $name."
  }
  "snow" {
    if ($Argument -notin "on", "off") { throw "Say snow on or snow off." }
    $isOn = ($Argument -eq "on").ToString().ToLower()
    Invoke-Lua "if not snowWeather_core then return 'Snow Anywhere is not installed.' end snowWeather_core.setModEnabled($isOn) return 'Snow $Argument'"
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
