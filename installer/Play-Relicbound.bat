@echo off
rem ===========================================================================
rem Play-Relicbound.bat — Windows 1-click installer/launcher for Relicbound.
rem No Git required. Uses only built-in PowerShell + browser download APIs.
rem Root: %LOCALAPPDATA%\Relicbound
rem ===========================================================================
setlocal

set "CRAFTLER_ROOT=%LOCALAPPDATA%\Relicbound"
set "LUANTI_DIR=%CRAFTLER_ROOT%\luanti"
set "LUANTI_EXE=%LUANTI_DIR%\bin\luanti.exe"
set "GAMES_DIR=%CRAFTLER_ROOT%\games"
set "GAME_DIR=%GAMES_DIR%\craftler"

echo.
echo === Relicbound launcher ===================================================================
echo Install root: %CRAFTLER_ROOT%
echo.

if not exist "%CRAFTLER_ROOT%" mkdir "%CRAFTLER_ROOT%"
if not exist "%GAMES_DIR%"   mkdir "%GAMES_DIR%"

rem ---------------------------------------------------------------------------
rem 1) Luanti engine — install if missing (latest win64 release from GitHub)
rem ---------------------------------------------------------------------------
if exist "%LUANTI_EXE%" goto :install_game

echo [1/2] Luanti not found - downloading latest stable win64 release...

powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ErrorActionPreference='Stop';" ^
  "$ProgressPreference='SilentlyContinue';" ^
  "$root='%CRAFTLER_ROOT%';" ^
  "$rel=Invoke-RestMethod 'https://api.github.com/repos/luanti-org/luanti/releases/latest' -Headers @{'User-Agent'='Relicbound-Installer'};" ^
  "$asset=$rel.assets | Where-Object { $_.name -match 'win64.*\.zip$' } | Select-Object -First 1;" ^
  "if (-not $asset) { Write-Host 'No win64 zip asset found in latest release.'; exit 1 };" ^
  "$zip=Join-Path $env:TEMP $asset.name;" ^
  "Write-Host ('Downloading ' + $asset.name + ' ...');" ^
  "Invoke-WebRequest $asset.browser_download_url -OutFile $zip;" ^
  "$dst=Join-Path $root 'luanti_tmp';" ^
  "if (Test-Path $dst) { Remove-Item $dst -Recurse -Force };" ^
  "Expand-Archive -Path $zip -DestinationPath $dst -Force;" ^
  "$inner=Get-ChildItem $dst | Select-Object -First 1;" ^
  "$final=Join-Path $root 'luanti';" ^
  "if (Test-Path $final) { Remove-Item $final -Recurse -Force };" ^
  "Move-Item (Join-Path $inner.FullName '*') $final;" ^
  "Remove-Item $dst,$zip -Recurse -Force;" ^
  "Write-Host 'Luanti installed to' $final;"

if not exist "%LUANTI_EXE%" (
    echo.
    echo ERROR: Luanti install failed - %LUANTI_EXE% not found.
    pause
    exit /b 1
)

:install_game
rem ---------------------------------------------------------------------------
rem 2) Craftler game — fetch main.zip from GitHub, replace games\craftler
rem ---------------------------------------------------------------------------
echo [2/2] Installing latest Relicbound game (main branch)...

powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ErrorActionPreference='Stop';" ^
  "$ProgressPreference='SilentlyContinue';" ^
  "$games='%GAMES_DIR%';" ^
  "$tmp=Join-Path $env:TEMP 'craftler_main.zip';" ^
  "$stage=Join-Path $env:TEMP ('craftler_stage_' + [Guid]::NewGuid());" ^
  "Invoke-WebRequest 'https://github.com/paridoth/craftler/archive/refs/heads/main.zip' -OutFile $tmp;" ^
  "Expand-Archive -Path $tmp -DestinationPath $stage -Force;" ^
  "$src=Get-ChildItem $stage | Select-Object -First 1 | ForEach-Object { $_.FullName };" ^
  "$dst=Join-Path $games 'craftler';" ^
  "if (Test-Path $dst) { Remove-Item $dst -Recurse -Force };" ^
  "Move-Item $src $dst;" ^
  "Remove-Item $stage,$tmp -Recurse -Force;" ^
  "Write-Host 'Game updated at' $dst;"

if not exist "%GAME_DIR%\game.conf" (
    echo.
    echo ERROR: Game install failed - %GAME_DIR%\game.conf not found.
    pause
    exit /b 1
)

rem ---------------------------------------------------------------------------
rem 3) Launch Luanti with the Relicbound (craftler) game selected
rem ---------------------------------------------------------------------------
echo Starting Luanti...
start "" "%LUANTI_EXE%" --gameid craftler --gamesdir "%GAMES_DIR%"
exit /b 0