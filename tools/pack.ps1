# SimpleTune: builds the zip that is uploaded to the BeamNG mod repository.
# Responsibility: pack the committed mod files (lua, scripts, settings) into
# simple_tune.zip with the game folders at the zip's root, then check the result.
#
# Usage, from any folder:  powershell -ExecutionPolicy Bypass -File tools\pack.ps1
# Options: -OutDir <folder> (default: Desktop), -AllowDirty (pack HEAD anyway).
#
# The zip is made from the last commit (git archive), never from loose files, so the
# upload always matches a commit. README, CLAUDE.md, LICENSE, art and git files stay
# out: the repository rules forbid readme files and unused files in a mod.

param(
  [string]$OutDir = [Environment]::GetFolderPath("Desktop"),
  [switch]$AllowDirty
)

$ErrorActionPreference = "Stop"

# Never rename: the repository replaces the old version by this exact file name.
$zipName = "simple_tune.zip"
$modFolders = @("lua", "scripts", "settings")
$requiredFiles = @(
  "scripts/simple_tune/modScript.lua",
  "lua/ge/extensions/simpleTune.lua",
  "lua/vehicle/extensions/simpleTuneVlua.lua",
  "lua/ge/extensions/core/input/actions/simple_tune.json",
  "settings/inputmaps/keyboard_simple_tune.json"
)

function Fail([string]$message) {
  Write-Host "ERROR: $message" -ForegroundColor Red
  exit 1
}

$repoRoot = Split-Path -Parent $PSScriptRoot
Set-Location $repoRoot

if (-not (Get-Command git -ErrorAction SilentlyContinue)) { Fail "git was not found." }
git rev-parse --is-inside-work-tree *> $null
if ($LASTEXITCODE -ne 0) { Fail "$repoRoot is not a git checkout." }

# The zip holds HEAD only, so uncommitted changes would silently be left out.
$dirty = git status --porcelain -- $modFolders
if ($dirty -and -not $AllowDirty) {
  Fail "Uncommitted changes in the mod folders. Commit them first, or pass -AllowDirty to pack the last commit anyway."
}

# The mod version and the README version line must agree (see CLAUDE.md).
$luaText = Get-Content -Raw "lua/ge/extensions/simpleTune.lua"
$luaMatch = [regex]::Match($luaText, 'local version = "([^"]+)"')
if (-not $luaMatch.Success) { Fail "No version found in simpleTune.lua." }
$version = $luaMatch.Groups[1].Value
$readmeText = Get-Content -Raw "README.md"
if ($readmeText -notmatch ("\*\*Version " + [regex]::Escape($version) + " ")) {
  Fail "README.md does not show version $version. Bump both together."
}

if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Path $OutDir | Out-Null }
$zipPath = Join-Path (Resolve-Path $OutDir) $zipName
if (Test-Path $zipPath) { Remove-Item $zipPath }

git archive --format=zip --output="$zipPath" HEAD -- $modFolders
if ($LASTEXITCODE -ne 0) { Fail "git archive failed." }

# Check the result: game folders at the root, nothing else, key files present.
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [System.IO.Compression.ZipFile]::OpenRead($zipPath)
try {
  $entries = @($zip.Entries | ForEach-Object { $_.FullName })
} finally {
  $zip.Dispose()
}

$topFolders = $entries | ForEach-Object { ($_ -split "/")[0] } | Sort-Object -Unique
$unexpected = $topFolders | Where-Object { $modFolders -notcontains $_ }
if ($unexpected) { Fail "Unexpected entries at the zip root: $($unexpected -join ', ')" }
foreach ($file in $requiredFiles) {
  if ($entries -notcontains $file) { Fail "Missing from the zip: $file" }
}

$fileCount = @($entries | Where-Object { -not $_.EndsWith("/") }).Count
$sizeKb = [math]::Round((Get-Item $zipPath).Length / 1KB)
$commit = git rev-parse --short HEAD
Write-Host "Packed SimpleTune $version (commit $commit): $fileCount files, $sizeKb KB"
Write-Host $zipPath
