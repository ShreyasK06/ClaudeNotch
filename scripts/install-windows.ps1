# Claude Notch installer for Windows. Run it in PowerShell with:
#   irm https://raw.githubusercontent.com/ShreyasK06/ClaudeNotch/main/scripts/install-windows.ps1 | iex
# It checks Claude Code and uv, downloads the latest Windows installer from the GitHub Releases and runs it.
$ErrorActionPreference = 'Stop'
$repo = 'ShreyasK06/ClaudeNotch'
function Say($m) { Write-Host $m -ForegroundColor Cyan }
function Die($m) { Write-Host "`nError: $m" -ForegroundColor Red; throw $m }

Say '1/4 Checking prerequisites'
$claude = (Get-Command claude -ErrorAction SilentlyContinue) -or (Test-Path "$env:USERPROFILE\.local\bin\claude.exe")
if (-not $claude) { Die 'Claude Code was not found. Install it from https://claude.com/claude-code, sign in once, then run this again.' }

$uvDirs = @("$env:USERPROFILE\.local\bin", "$env:LOCALAPPDATA\Microsoft\WinGet\Links") +
  @(Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages" -Directory -Filter 'astral-sh.uv*' -ErrorAction SilentlyContinue | ForEach-Object FullName)
$haveUv = (Get-Command uvx -ErrorAction SilentlyContinue) -or ($uvDirs | Where-Object { Test-Path (Join-Path $_ 'uvx.exe') })
if (-not $haveUv) {
  Say 'uv (runs the desktop-control tool) is not installed.'
  $a = Read-Host 'Install it now with winget? [y/N]'
  if ($a -match '^[yY]') { winget install --source winget --id astral-sh.uv -e --accept-package-agreements --accept-source-agreements }
  else { Die 'Install uv first: winget install --source winget astral-sh.uv   then run this again.' }
}

Say '2/4 Finding the latest Windows release'
$rel = Invoke-RestMethod "https://api.github.com/repos/$repo/releases" -Headers @{ 'User-Agent' = 'claude-notch-installer' } |
  Where-Object { $_.tag_name -like 'win-v*' -and -not $_.draft } | Select-Object -First 1
if (-not $rel) { Die 'No Windows release found yet. See https://github.com/ShreyasK06/ClaudeNotch for build-from-source steps.' }
$asset = $rel.assets | Where-Object { $_.name -like '*.exe' } | Select-Object -First 1
if (-not $asset) { Die "Release $($rel.tag_name) has no installer attached." }

Say "3/4 Downloading $($asset.name) ($([math]::Round($asset.size / 1MB)) MB)"
$file = Join-Path $env:TEMP $asset.name
Invoke-WebRequest $asset.browser_download_url -OutFile $file -Headers @{ 'User-Agent' = 'claude-notch-installer' }

Say '4/4 Running the installer'
Write-Host 'Windows may show a SmartScreen warning because the app is not code-signed yet: choose "More info", then "Run anyway".'
Start-Process $file -Wait
Write-Host "`nDone. Start 'Claude Notch' from the Start menu, then press Ctrl+Alt+S and ask Claude to do something." -ForegroundColor Green
