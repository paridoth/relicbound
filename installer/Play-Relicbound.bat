@echo off
rem ===========================================================================
rem Play-Relicbound.bat — Windows 1-click installer/launcher for Relicbound.
rem No Git required. Uses only built-in PowerShell + browser download APIs.
rem Root: %LOCALAPPDATA%\Relicbound
rem ===========================================================================
setlocal

set "RELICBOUND_ROOT=%LOCALAPPDATA%\Relicbound"
set "LUANTI_DIR=%RELICBOUND_ROOT%\luanti"
set "LUANTI_EXE=%LUANTI_DIR%\bin\luanti.exe"
set "GAMES_DIR=%LUANTI_DIR%\games"
set "GAME_DIR=%GAMES_DIR%\relicbound"

echo.
echo === Relicbound launcher ===================================================================
echo Install root: %RELICBOUND_ROOT%
echo.

if not exist "%RELICBOUND_ROOT%" mkdir "%RELICBOUND_ROOT%"

rem ---------------------------------------------------------------------------
rem 1) Luanti engine — install if missing (latest win64 release from GitHub)
rem ---------------------------------------------------------------------------
if exist "%LUANTI_EXE%" goto :install_game

echo [1/2] Luanti not found - downloading latest stable win64 release...

powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ErrorActionPreference='Stop';" ^
  "$ProgressPreference='SilentlyContinue';" ^
  "$root='%RELICBOUND_ROOT%';" ^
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
  "New-Item -ItemType Directory -Force -Path $final | Out-Null;" ^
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
if not exist "%GAMES_DIR%" mkdir "%GAMES_DIR%"
rem ---------------------------------------------------------------------------
rem 2) Relicbound game — fetch main.zip from GitHub, replace games\relicbound
rem ---------------------------------------------------------------------------
echo [2/2] Installing latest Relicbound game (main branch)...

powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ErrorActionPreference='Stop';" ^
  "$ProgressPreference='SilentlyContinue';" ^
  "$games='%GAMES_DIR%';" ^
  "$tmp=Join-Path $env:TEMP 'relicbound_main.zip';" ^
  "$stage=Join-Path $env:TEMP ('relicbound_stage_' + [Guid]::NewGuid());" ^
  "Invoke-WebRequest 'https://github.com/paridoth/relicbound/archive/refs/heads/main.zip' -OutFile $tmp;" ^
  "Expand-Archive -Path $tmp -DestinationPath $stage -Force;" ^
  "$src=Get-ChildItem $stage | Select-Object -First 1 | ForEach-Object { $_.FullName };" ^
  "$dst=Join-Path $games 'relicbound';" ^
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
rem 3) Configure LAN NPC LLM endpoint in portable minetest.conf (safe/idempotent)
rem ---------------------------------------------------------------------------
set "CONF_FILE=%LUANTI_DIR%\minetest.conf"
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$conf='%CONF_FILE%';" ^
  "$lines = if (Test-Path $conf) { Get-Content $conf } else { @() };" ^
  "function Set-Conf($k, $v) {" ^
  "  $pat = '^' + [regex]::Escape($k) + '\s*=';" ^
  "  if ($script:lines -match $pat) { $script:lines = $script:lines -replace ($pat + '.*'), ($k + ' = ' + $v) }" ^
  "  else { $script:lines += ($k + ' = ' + $v) }" ^
  "}" ^
  "Set-Conf 'secure.http_mods' 'craftler_npc';" ^
  "Set-Conf 'craftler_npc.llm_url' 'http://192.168.86.52:8080/v1/chat/completions';" ^
  "Set-Conf 'craftler_npc.llm_model' 'qwen3-8b';" ^
  "Set-Conf 'craftler_npc.voice_enabled' 'false';" ^
  "Set-Conf 'craftler_npc.voice_url' 'http://127.0.0.1:8765';" ^
  "Set-Conf 'keymap_inventory' 'KEY_KEY_E';" ^
  "Set-Conf 'keymap_special1' 'KEY_LCONTROL';" ^
  "Set-Conf 'keymap_sneak' 'KEY_LSHIFT';" ^
  "if (-not ($lines -match '^craftler_npc\.llm_api_key\s*=')) {" ^
  "  $k = $env:RELICBOUND_LLM_KEY;" ^
  "  if (-not $k) { $k = Read-Host 'Enter LAN NPC LLM API key (or press Enter to skip for offline mode)' };" ^
  "  if ($k) { Set-Conf 'craftler_npc.llm_api_key' $k }" ^
  "}" ^
  "Set-Content -Path $conf -Value $lines -Encoding ASCII;"

rem ---------------------------------------------------------------------------
rem 4) Voice Bridge venv (TTS + Mic STT, automatic when real python is installed)
rem ---------------------------------------------------------------------------
set "VOICE_VENV=%RELICBOUND_ROOT%\voice-venv"
set "VOICE_PY=%VOICE_VENV%\Scripts\python.exe"
python -c "import sys; assert sys.version_info >= (3, 9)" >nul 2>&1
if %errorlevel%==0 (
    if not exist "%VOICE_PY%" (
        echo Setting up Voice Bridge ^(first-time STT/TTS setup^)...
        python -m venv "%VOICE_VENV%"
        if exist "%VOICE_PY%" "%VOICE_PY%" -m pip install -q faster-whisper sounddevice numpy
    )
    if exist "%VOICE_PY%" (
        powershell -NoProfile -ExecutionPolicy Bypass -Command "$f='%CONF_FILE%'; (Get-Content $f) -replace '^craftler_npc\.voice_enabled\s*=.*','craftler_npc.voice_enabled = true' | Set-Content $f -Encoding ASCII"
        start /b "" "%VOICE_PY%" "%GAME_DIR%\tools\voice_bridge.py"
    )
)

rem ---------------------------------------------------------------------------
rem 5) Launch Luanti with the Relicbound game selected
rem ---------------------------------------------------------------------------
echo Starting Luanti...
"%LUANTI_EXE%" --gameid relicbound --config "%CONF_FILE%"
if errorlevel 1 (
    echo.
    echo ERROR: Luanti exited with code %errorlevel%.
    pause
    exit /b %errorlevel%
)
exit /b 0
