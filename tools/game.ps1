# SimpleTune: drives a running game from the command line, for testing without the screen.
# Responsibility: start or stop the game and call the tools of the game's own MCP server
# (lua/ge/extensions/mcp in the game folder), which listens on this PC only.
# Developer tool: it is not part of the mod and is never packed into simple_tune.zip.
# Always finish with "stop" or "off", so that the server does not stay on for normal play.
#
# Usage, from PowerShell:  & tools\game.ps1 <command> [argument]
# (Called with "powershell -File", quotes inside an argument get lost: use the form above.)
#   start            start the game with the MCP server on, wait until it answers
#   stop             switch the MCP server off again and close the game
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

switch ($Command) {
  "start" {
    if (-not (Test-Server)) {
      if (Get-Process "BeamNG.drive.x64" -ErrorAction SilentlyContinue) {
        throw "The game is running without its MCP server. Close the game and run start again."
      }
      Start-Process $gameExe -ArgumentList "-enablemcp" -WorkingDirectory (Split-Path (Split-Path $gameExe))
      $deadline = (Get-Date).AddSeconds(120)
      while (-not (Test-Server)) {
        if ((Get-Date) -gt $deadline) { throw "The game did not answer on $url within 120 seconds." }
        Start-Sleep -Seconds 2
      }
    }
    Write-Host "Game is up on $url"
  }
  "off" {
    Disable-Server
    Write-Host "MCP server is off and will stay off until the next start."
  }
  "stop" {
    Disable-Server
    $game = Get-Process "BeamNG.drive.x64" -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 }
    if (-not $game) { Write-Host "The game is not running."; break }
    $game | ForEach-Object { $_.CloseMainWindow() | Out-Null }
    $game | Wait-Process -Timeout 60 -ErrorAction SilentlyContinue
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
  "shot" {
    # The game's own screenshot leaves ImGui windows out, so the game window is copied from
    # the screen instead. It is held on top of other windows for a moment, without taking focus.
    Add-Type -AssemblyName System.Drawing
    Add-Type -Namespace SimpleTuneDev -Name Win32 -MemberDefinition @"
[DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr window, out RECT rect);
[DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr window, ref POINT point);
[DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr window, IntPtr after, int x, int y, int cx, int cy, uint flags);
[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
public struct RECT { public int Left, Top, Right, Bottom; }
public struct POINT { public int X, Y; }
"@
    [SimpleTuneDev.Win32]::SetProcessDPIAware() | Out-Null
    $game = Get-Process "BeamNG.drive.x64" -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
    if (-not $game) { throw "The game window was not found." }
    $window = $game.MainWindowHandle
    $rect = New-Object SimpleTuneDev.Win32+RECT
    $origin = New-Object SimpleTuneDev.Win32+POINT
    [SimpleTuneDev.Win32]::GetClientRect($window, [ref]$rect) | Out-Null
    [SimpleTuneDev.Win32]::ClientToScreen($window, [ref]$origin) | Out-Null
    if ($rect.Right -le 0 -or $rect.Bottom -le 0) { throw "The game window is minimized." }
    $noMoveNoSizeNoActivate = 0x0001 -bor 0x0002 -bor 0x0010
    $folder = Join-Path $env:LOCALAPPDATA "BeamNG\BeamNG.drive\current\screenshots\mcp"
    if (-not (Test-Path $folder)) { New-Item -ItemType Directory -Path $folder | Out-Null }
    $path = Join-Path $folder ("window_" + (Get-Date -Format "yyyyMMdd_HHmmss_fff") + ".png")
    $bitmap = New-Object System.Drawing.Bitmap $rect.Right, $rect.Bottom
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    try {
      [SimpleTuneDev.Win32]::SetWindowPos($window, [IntPtr](-1), 0, 0, 0, 0, $noMoveNoSizeNoActivate) | Out-Null # topmost
      Start-Sleep -Milliseconds 400
      $graphics.CopyFromScreen($origin.X, $origin.Y, 0, 0, $bitmap.Size)
    } finally {
      [SimpleTuneDev.Win32]::SetWindowPos($window, [IntPtr](-2), 0, 0, 0, 0, $noMoveNoSizeNoActivate) | Out-Null # not topmost
      $graphics.Dispose()
    }
    $bitmap.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    $bitmap.Dispose()
    Write-Host $path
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
