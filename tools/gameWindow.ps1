# SimpleTune: where and how the test game is shown.
# Responsibility: keep the test game silent and on the second monitor, change its window form and
# size, and put the player's own display, graphics and volume settings back after testing.
# Loaded by game.ps1 (keep the two files in the same folder). Developer tool, never packed.

Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms
if (-not ("SimpleTuneDev.Window" -as [type])) {
  Add-Type -Namespace SimpleTuneDev -Name Window -MemberDefinition @"
[DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr window, out RECT rect);
[DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr window, out RECT rect);
[DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr window, ref POINT point);
[DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr window, IntPtr after, int x, int y, int cx, int cy, uint flags);
[DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr window, IntPtr target, uint flags);
[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
public struct RECT { public int Left, Top, Right, Bottom; }
public struct POINT { public int X, Y; }
"@
}
[SimpleTuneDev.Window]::SetProcessDPIAware() | Out-Null

$userFolder = Join-Path $env:LOCALAPPDATA "BeamNG\BeamNG.drive\current"
$settingsFile = Join-Path $userFolder "settings\settings.json"
$enginePrefsFile = Join-Path $userFolder "settings\game-settings.json"
$modFolder = Join-Path $userFolder "mods\unpacked\simple_tune"
$modSettings = Join-Path $userFolder "settings\simpleTune" # the player's saved builds, units and pinned gauges
$testSettings = Join-Path $userFolder "st_dev\lastTest" # what the last test made of them
$snowSettings = Join-Path $userFolder "settings\snowWeather.json" # of the mod Snow Anywhere, if the player has it
$savedFolder = Join-Path $userFolder "st_dev\playerDisplay" # exists only while the test settings are in use
# Every setting that a test session, a window form or a quality preset changes. One line each in settings.json.
$displaySetting = '^\s*"(Graphic\w*|PostFX\w*|WindowPlacement|AudioMasterVol|enableMcp|fpsLimitBackgroundEnabled|SkipGenerateLicencePlate|vehicleShadowEnabled|lastSplitCastersEnabled)"\s*:'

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
  $rect = New-Object SimpleTuneDev.Window+RECT
  [SimpleTuneDev.Window]::GetWindowRect($window, [ref]$rect) | Out-Null
  $center = New-Object System.Drawing.Point ([int](($rect.Left + $rect.Right) / 2)), ([int](($rect.Top + $rect.Bottom) / 2))
  return (Get-TestScreen).Bounds.Contains($center)
}

# Gives the window this drawing area size in the middle of the second monitor, without taking focus.
# With no size only the position changes.
function Move-ToTestScreen([IntPtr]$window, [int]$width = 0, [int]$height = 0) {
  $area = (Get-TestScreen).WorkingArea
  $outer = New-Object SimpleTuneDev.Window+RECT
  $inner = New-Object SimpleTuneDev.Window+RECT
  [SimpleTuneDev.Window]::GetWindowRect($window, [ref]$outer) | Out-Null
  [SimpleTuneDev.Window]::GetClientRect($window, [ref]$inner) | Out-Null
  $outerWidth = $outer.Right - $outer.Left
  $outerHeight = $outer.Bottom - $outer.Top
  if ($width -gt 0) {
    $outerWidth += $width - $inner.Right
    $outerHeight += $height - $inner.Bottom
  }
  $x = $area.X + [Math]::Max(0, [int](($area.Width - $outerWidth) / 2))
  $y = $area.Y + [Math]::Max(0, [int](($area.Height - $outerHeight) / 2))
  $noZOrderNoActivate = 0x0004 -bor 0x0010
  [SimpleTuneDev.Window]::SetWindowPos($window, [IntPtr]::Zero, $x, $y, $outerWidth, $outerHeight, $noZOrderNoActivate) | Out-Null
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
  # Copied anew each time, also after a test that was cut short: the player may have saved builds since.
  $savedMod = Join-Path $savedFolder "simpleTune"
  if (Test-Path $savedMod) { Remove-Item $savedMod -Recurse }
  if (Test-Path $modSettings) { Copy-Item $modSettings $savedMod -Recurse }
  # Tests run on dry roads: the snow mod starts switched off. "game.ps1 snow on" is for the one check with it.
  if (Test-Path $snowSettings) {
    # After a test that was cut short the file still says "off", so the first copy is the player's.
    if (-not (Test-Path (Join-Path $savedFolder "snowWeather.json"))) { Copy-Item $snowSettings $savedFolder }
    Write-Text $snowSettings ([System.IO.File]::ReadAllText($snowSettings) -replace '"modEnabled":\s*true', '"modEnabled":false')
  }
  $driver = $screen.DeviceName.Replace("\", "/")
  $left = $screen.WorkingArea.X + 40
  $top = $screen.WorkingArea.Y + 20
  $placement = "0 1 -1 -1 -1 -1 $left $top $($top + $height + 39) $($left + $width + 16)" # left top bottom right
  $kept = [System.IO.File]::ReadAllLines((Join-Path $savedFolder "settings.json")) |
    Where-Object { $_ -match $displaySetting -and $_ -notmatch '"(GraphicDisplay\w+|WindowPlacement|AudioMasterVol|enableMcp|fpsLimitBackgroundEnabled)"' }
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
  $savedMod = Join-Path $savedFolder "simpleTune"
  if (Test-Path $savedMod) {
    if (Test-Path $testSettings) { Remove-Item $testSettings -Recurse }
    if (Test-Path $modSettings) { Move-Item $modSettings $testSettings }
    Copy-Item $savedMod $modSettings -Recurse
  }
  $savedSnow = Join-Path $savedFolder "snowWeather.json"
  if (Test-Path $savedSnow) { Copy-Item $savedSnow $snowSettings -Force }
  Remove-Item $savedFolder -Recurse
  Write-Host "Your own display, graphics, volume, snow and SimpleTune settings are back."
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
  $rect = New-Object SimpleTuneDev.Window+RECT
  [SimpleTuneDev.Window]::GetClientRect((Get-GameWindow), [ref]$rect) | Out-Null
  $state = Invoke-Lua "return settings.getValue('GraphicDisplayModes') .. ', quality ' .. settings.getValue('GraphicOverallQuality')"
  return "$($rect.Right)x$($rect.Bottom), $state"
}

# Asks Windows for a picture of the game's window, the SimpleTune window included. It works while
# other windows cover the game, and changes neither the focus nor the order of the windows.
function Save-WindowShot {
  $window = Get-GameWindow
  if ($window -eq [IntPtr]::Zero) { throw "The game window was not found." }
  $rect = New-Object SimpleTuneDev.Window+RECT
  [SimpleTuneDev.Window]::GetClientRect($window, [ref]$rect) | Out-Null
  if ($rect.Right -le 0 -or $rect.Bottom -le 0) { throw "The game window is minimized." }
  $bitmap = New-Object System.Drawing.Bitmap $rect.Right, $rect.Bottom
  $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
  $target = $graphics.GetHdc()
  $clientOnlyFullContent = 0x1 -bor 0x2
  $isCopied = [SimpleTuneDev.Window]::PrintWindow($window, $target, $clientOnlyFullContent)
  $graphics.ReleaseHdc($target)
  $graphics.Dispose()
  if (-not $isCopied) { $bitmap.Dispose(); throw "Windows gave no picture of the game window." }
  $path = Get-ShotPath "window" "png"
  $bitmap.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
  $bitmap.Dispose()
  return $path
}

function Get-ShotPath([string]$name, [string]$ending) {
  $folder = Join-Path $userFolder "screenshots\mcp"
  if (-not (Test-Path $folder)) { New-Item -ItemType Directory -Path $folder | Out-Null }
  return Join-Path $folder ($name + "_" + (Get-Date -Format "yyyyMMdd_HHmmss_fff") + "." + $ending)
}

# Puts pictures side by side on one sheet, each with its label, so that one look is enough.
# shots: a list of @{Path; Label}.
function Save-Sheet($shots) {
  $columns = if ($shots.Count -le 4) { 2 } else { 3 }
  $cellWidth, $cellHeight, $labelHeight = 800, 500, 26
  $rows = [Math]::Ceiling($shots.Count / $columns)
  $sheet = New-Object System.Drawing.Bitmap ($columns * $cellWidth), ([int]$rows * ($cellHeight + $labelHeight))
  $graphics = [System.Drawing.Graphics]::FromImage($sheet)
  $graphics.InterpolationMode = "HighQualityBicubic"
  $font = New-Object System.Drawing.Font "Segoe UI", 12
  for ($i = 0; $i -lt $shots.Count; $i++) {
    $left = ($i % $columns) * $cellWidth
    $top = [Math]::Floor($i / $columns) * ($cellHeight + $labelHeight)
    $picture = [System.Drawing.Image]::FromFile($shots[$i].Path)
    $scale = [Math]::Min(($cellWidth - 8) / $picture.Width, $cellHeight / $picture.Height)
    $graphics.DrawString($shots[$i].Label, $font, [System.Drawing.Brushes]::White, $left, $top)
    $graphics.DrawImage($picture, [int]$left, [int]($top + $labelHeight), [int]($picture.Width * $scale), [int]($picture.Height * $scale))
    $picture.Dispose()
  }
  $path = Get-ShotPath "sheet" "png"
  $sheet.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
  $font.Dispose(); $graphics.Dispose(); $sheet.Dispose()
  return $path
}
