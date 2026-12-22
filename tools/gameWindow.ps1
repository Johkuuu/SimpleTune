# SimpleTune: where and how the test game is shown.
# Responsibility: keep the test game silent and on the second monitor, change its window form and
# size, and put the player's own display, graphics and volume settings back after testing.
# Loaded by game.ps1 (keep the two files in the same folder). Developer tool, never packed.

Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms
if (-not ("SimpleTuneDev.Win32" -as [type])) {
  Add-Type -Namespace SimpleTuneDev -Name Win32 -MemberDefinition @"
[DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr window, out RECT rect);
[DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr window, out RECT rect);
[DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr window, ref POINT point);
[DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr window, IntPtr after, int x, int y, int cx, int cy, uint flags);
[DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
public struct RECT { public int Left, Top, Right, Bottom; }
public struct POINT { public int X, Y; }
"@
}
[SimpleTuneDev.Win32]::SetProcessDPIAware() | Out-Null

$userFolder = Join-Path $env:LOCALAPPDATA "BeamNG\BeamNG.drive\current"
$settingsFile = Join-Path $userFolder "settings\settings.json"
$enginePrefsFile = Join-Path $userFolder "settings\game-settings.json"
$savedFolder = Join-Path $userFolder "st_dev\playerDisplay" # exists only while the test settings are in use
# Every setting that a test session, a window form or a quality preset changes. One line each in settings.json.
$displaySetting = '^\s*"(Graphic\w*|PostFX\w*|WindowPlacement|AudioMasterVol|enableMcp|SkipGenerateLicencePlate|vehicleShadowEnabled|lastSplitCastersEnabled)"\s*:'

function Get-TestScreen {
  $screen = [System.Windows.Forms.Screen]::AllScreens | Where-Object { -not $_.Primary } | Select-Object -First 1
  if (-not $screen) { throw "There is no second monitor, and the test game must not open on the first one." }
  return $screen
}

function Get-GameWindow {
  $game = Get-Process "BeamNG.drive.x64" -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
  if ($game) { return $game.MainWindowHandle }
  return [IntPtr]::Zero
}

function Test-OnTestScreen([IntPtr]$window) {
  $rect = New-Object SimpleTuneDev.Win32+RECT
  [SimpleTuneDev.Win32]::GetWindowRect($window, [ref]$rect) | Out-Null
  $center = New-Object System.Drawing.Point ([int](($rect.Left + $rect.Right) / 2)), ([int](($rect.Top + $rect.Bottom) / 2))
  return (Get-TestScreen).Bounds.Contains($center)
}

# Gives the window this drawing area size in the middle of the second monitor, without taking focus.
# With no size only the position changes.
function Move-ToTestScreen([IntPtr]$window, [int]$width = 0, [int]$height = 0) {
  $area = (Get-TestScreen).WorkingArea
  $outer = New-Object SimpleTuneDev.Win32+RECT
  $inner = New-Object SimpleTuneDev.Win32+RECT
  [SimpleTuneDev.Win32]::GetWindowRect($window, [ref]$outer) | Out-Null
  [SimpleTuneDev.Win32]::GetClientRect($window, [ref]$inner) | Out-Null
  $outerWidth = $outer.Right - $outer.Left
  $outerHeight = $outer.Bottom - $outer.Top
  if ($width -gt 0) {
    $outerWidth += $width - $inner.Right
    $outerHeight += $height - $inner.Bottom
  }
  $x = $area.X + [Math]::Max(0, [int](($area.Width - $outerWidth) / 2))
  $y = $area.Y + [Math]::Max(0, [int](($area.Height - $outerHeight) / 2))
  $noZOrderNoActivate = 0x0004 -bor 0x0010
  [SimpleTuneDev.Win32]::SetWindowPos($window, [IntPtr]::Zero, $x, $y, $outerWidth, $outerHeight, $noZOrderNoActivate) | Out-Null
}

function Write-Text([string]$path, [string]$text) {
  [System.IO.File]::WriteAllText($path, $text, (New-Object System.Text.UTF8Encoding $false))
}

# Replaces the display settings in settings.json with the given lines, leaves the rest as it is.
function Set-DisplayLines([string[]]$displayLines) {
  $other = [System.IO.File]::ReadAllLines($settingsFile) | Where-Object { $_ -notmatch $displaySetting }
  $new = @($displayLines | Where-Object { $_ } | ForEach-Object { $_.TrimEnd().TrimEnd(",") + "," })
  $lines = @($other[0]) + $new + @($other | Select-Object -Skip 1)
  $text = ($lines -join "`n") -replace ',(\s*\}\s*)$', '$1' # no comma after the last setting
  $text | ConvertFrom-Json | Out-Null # throws instead of writing a broken file
  Write-Text $settingsFile $text
}

# Before the game starts: remembers the player's settings and makes the game open muted, in a
# window on the second monitor. Settings left over from a test that was cut short are kept, not overwritten.
function Set-TestDisplay([int]$width, [int]$height) {
  $screen = Get-TestScreen
  if (-not (Test-Path $savedFolder)) {
    New-Item -ItemType Directory -Path "$savedFolder.new" -Force | Out-Null
    Copy-Item $settingsFile, $enginePrefsFile "$savedFolder.new"
    Move-Item "$savedFolder.new" $savedFolder
  }
  $driver = $screen.DeviceName.Replace("\", "/")
  $left = $screen.WorkingArea.X + 40
  $top = $screen.WorkingArea.Y + 20
  $placement = "0 1 -1 -1 -1 -1 $left $top $($top + $height + 39) $($left + $width + 16)" # left top bottom right
  $kept = [System.IO.File]::ReadAllLines((Join-Path $savedFolder "settings.json")) |
    Where-Object { $_ -match $displaySetting -and $_ -notmatch '"(GraphicDisplay\w+|WindowPlacement|AudioMasterVol|enableMcp)"' }
  Set-DisplayLines (@($kept) + @(
    "  `"GraphicDisplayDriver`":`"$driver`"", '  "GraphicDisplayModes":"Window"', '  "AudioMasterVol":0',
    "  `"GraphicDisplayResolutions`":`"$width $height`"", "  `"WindowPlacement`":`"$placement`""))
  $prefs = [System.IO.File]::ReadAllText($enginePrefsFile)
  $device = '"displayOutputDevice": "' + $screen.DeviceName.Replace("\", "\\") + '"'
  $prefs = [regex]::Replace($prefs, '"displayOutputDevice":\s*"[^"]*"', { param($match) $device })
  Write-Text $enginePrefsFile ($prefs -replace '"AudioChannelMaster":\s*[\d.]+', '"AudioChannelMaster": 0')
}

# After the game has closed: the player's own display, graphics and volume settings come back.
function Restore-PlayerDisplay {
  if (-not (Test-Path $savedFolder)) { return }
  if (Get-Process "BeamNG.drive.x64" -ErrorAction SilentlyContinue) {
    throw "The game is still running, so your display settings are not back yet. Close it and run stop again."
  }
  $saved = Join-Path $savedFolder "settings.json"
  Set-DisplayLines ([System.IO.File]::ReadAllLines($saved) | Where-Object { $_ -match $displaySetting })
  Copy-Item (Join-Path $savedFolder "game-settings.json") $enginePrefsFile -Force
  Remove-Item $savedFolder -Recurse
  Write-Host "Your own display, graphics and volume settings are back."
}

# mode: Window, Borderless or Fullscreen. A size is used for a window only.
function Set-GameDisplay([string]$mode, [int]$width, [int]$height) {
  $screen = Get-TestScreen
  if ($mode -ne "Window") { $width = $screen.Bounds.Width; $height = $screen.Bounds.Height }
  elseif ($width + 16 -gt $screen.WorkingArea.Width -or $height + 39 -gt $screen.WorkingArea.Height) {
    throw "A $width x $height window does not fit on the second monitor."
  }
  $driver = $screen.DeviceName.Replace("\", "/")
  Invoke-Lua "core_settings_graphic.load({GraphicDisplayDriver = '$driver', GraphicDisplayModes = '$mode', GraphicDisplayResolutions = '$width $height'})" | Out-Null
  Start-Sleep -Milliseconds 1500
  $window = Get-GameWindow
  if ($mode -eq "Window") {
    Move-ToTestScreen $window $width $height
    Start-Sleep -Milliseconds 700
  }
  if (-not (Test-OnTestScreen $window)) {
    if ($mode -eq "Window") { throw "The game window did not stay on the second monitor." }
    Set-GameDisplay "Window" 1600 900
    throw "$mode did not open on the second monitor, so the game went back to a window."
  }
}

function Get-DisplayText {
  $rect = New-Object SimpleTuneDev.Win32+RECT
  [SimpleTuneDev.Win32]::GetClientRect((Get-GameWindow), [ref]$rect) | Out-Null
  $state = Invoke-Lua "return settings.getValue('GraphicDisplayModes') .. ', quality ' .. settings.getValue('GraphicOverallQuality')"
  return "$($rect.Right)x$($rect.Bottom), $state"
}

# Copies the game window from the screen, because the game's own screenshot leaves ImGui windows
# out. It is held on top of other windows for a moment, without taking focus.
function Save-WindowShot {
  $window = Get-GameWindow
  if ($window -eq [IntPtr]::Zero) { throw "The game window was not found." }
  $rect = New-Object SimpleTuneDev.Win32+RECT
  $origin = New-Object SimpleTuneDev.Win32+POINT
  [SimpleTuneDev.Win32]::GetClientRect($window, [ref]$rect) | Out-Null
  [SimpleTuneDev.Win32]::ClientToScreen($window, [ref]$origin) | Out-Null
  if ($rect.Right -le 0 -or $rect.Bottom -le 0) { throw "The game window is minimized." }
  $noMoveNoSizeNoActivate = 0x0001 -bor 0x0002 -bor 0x0010
  $folder = Join-Path $userFolder "screenshots\mcp"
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
  return $path
}
