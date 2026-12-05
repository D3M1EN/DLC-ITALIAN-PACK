@echo off
rem ===========================================================================
rem  Italian Pack - launcher with silent update check
rem  ASCII only. CRLF only. No PS. No wmi-tool. No Python required.
rem
rem  Behaviour:
rem    * starts the game immediately if no update is available or offline
rem    * checks the release channel quietly, at most once per day
rem    * asks before changing anything:  "update now?  yes / no"
rem    * NO  -> the game starts on the version that is already installed
rem    * YES -> only the small patch archive is downloaded and applied,
rem             the full installer is never downloaded again
rem  Flags:  --skip-update   launch without any network access
rem          --force-update  ignore the daily cooldown
rem ===========================================================================

setlocal EnableExtensions EnableDelayedExpansion
cd /d "%~dp0"
set "MODDIR=%CD%"
pushd "%MODDIR%\.."
set "GAMEDIR=%CD%"
popd
call "%MODDIR%\config.cmd"
set "LIB=%MODDIR%\lib\common.cmd"
title Italian Pack - Launcher
set "LOGDIR=%MODDIR%\logs"
if not exist "%LOGDIR%" mkdir "%LOGDIR%" >nul 2>&1

set /a LOGN=1
:pick_log
if exist "%LOGDIR%\play-!LOGN!.log" (set /a LOGN+=1 & goto :pick_log)
set "IP_LOG_FILE=%LOGDIR%\play-!LOGN!.log"
echo Italian Pack launcher session >"%IP_LOG_FILE%"

set "SKIP=0"
set "FORCE=0"
for %%A in (%*) do (
    if /i "%%~A"=="--skip-update" set "SKIP=1"
    if /i "%%~A"=="--force-update" set "FORCE=1"
)
call "%LIB%" log INFO "launcher start, skip=%SKIP% force=%FORCE%"

rem ---------------------------------------------------------------------------
rem  preconditions - these never block the game from starting
rem ---------------------------------------------------------------------------
if not exist "%GAMEDIR%\%IP_GAME_EXE%" goto :no_game
call "%LIB%" readkv "%MODDIR%\version.txt" version LOCAL_VER
call "%LIB%" readkv "%MODDIR%\version.txt" version_id LOCAL_ID
if not defined LOCAL_ID set "LOCAL_ID=0"
if not defined LOCAL_VER set "LOCAL_VER=unknown"
call "%LIB%" log INFO "installed version %LOCAL_VER% id %LOCAL_ID%"

if "%SKIP%"=="1" goto :launch
if "%FORCE%"=="0" (
    rem -- daily cooldown: .lastcheck is created by every successful check
    if exist "%MODDIR%\.lastcheck" (
        forfiles /P "%MODDIR%" /M ".lastcheck" /D -1 /C "cmd /c exit 0" >nul 2>&1
        if not errorlevel 1 (
            call "%LIB%" log INFO "update check skipped, cooldown active"
            goto :launch
        )
    )
)

rem ---------------------------------------------------------------------------
rem  silent check
rem ---------------------------------------------------------------------------
set "TMPD=%TEMP%\italianpack-%RANDOM%%RANDOM%"
mkdir "%TMPD%" >nul 2>&1
set "LATEST=%TMPD%\latest.txt"
call "%LIB%" fetch "%IP_UPDATE_URL%" "%LATEST%" %IP_UPDATE_TIMEOUT%
if errorlevel 1 (
    call "%LIB%" log WARN "update check failed - network, proxy or no release published"
    goto :launch_cleanup
)

call "%LIB%" readkv "%LATEST%" version REMOTE_VER
call "%LIB%" readkv "%LATEST%" version_id REMOTE_ID
if not defined REMOTE_ID goto :launch_cleanup
if not defined REMOTE_VER set "REMOTE_VER=?"

call "%LIB%" log INFO "remote version %REMOTE_VER% id %REMOTE_ID%"
if %REMOTE_ID% LEQ %LOCAL_ID% (
    call "%LIB%" log INFO "already up to date"
    type nul >"%MODDIR%\.lastcheck"
    goto :launch_cleanup
)

rem ---------------------------------------------------------------------------
rem  update is available - this is the only moment the user is interrupted
rem ---------------------------------------------------------------------------
echo.
echo  ===========================================================================
echo   Italian Pack - update available
echo  ===========================================================================
echo.
echo   Installed : v%LOCAL_VER%
echo   Available : v%REMOTE_VER%
echo.
call "%LIB%" readkv "%LATEST%" notes_url NOTES_URL
if defined NOTES_URL echo   Release notes: %NOTES_URL%
echo.
echo   The patch only replaces the files that changed. The installer and
echo   the game archives are not downloaded again.
echo.
call "%LIB%" ask_t "Update now?" Y 25
if "%IP_ANSWER%"=="N" (
    call "%LIB%" log INFO "user declined update"
    type nul >"%MODDIR%\.lastcheck"
    echo.
    echo   Continuing with v%LOCAL_VER%.
    goto :launch_cleanup
)

call "%LIB%" is_running "%IP_GAME_EXE%" RUNNING
if "%RUNNING%"=="1" (
    echo.
    echo   Close the game first - files cannot be replaced while it runs.
    call "%LIB%" log WARN "cannot update while game is running"
    goto :launch_cleanup
)

call "%LIB%" readkv "%LATEST%" patch_from_id PATCH_FROM
call "%LIB%" readkv "%LATEST%" patch_url PATCH_URL
call "%LIB%" readkv "%LATEST%" patch_sha256 PATCH_SHA
call "%LIB%" readkv "%LATEST%" patch_size PATCH_SIZE
if not defined PATCH_URL goto :too_old
if not defined PATCH_FROM set "PATCH_FROM=0"
if %LOCAL_ID% LSS %PATCH_FROM% goto :too_old

echo.
echo   Downloading patch, %PATCH_SIZE% bytes...
set "ZIP=%TMPD%\patch.zip"
if exist "%SystemRoot%\System32\curl.exe" (
    "%SystemRoot%\System32\curl.exe" -fL --retry 2 --connect-timeout 10 -o "%ZIP%" "%PATCH_URL%"
) else (
    certutil -urlcache -split -f "%PATCH_URL%" "%ZIP%" >nul 2>&1
)
if not exist "%ZIP%" (
    call "%LIB%" log ERROR "patch download failed"
    echo   Download failed. Nothing was changed, starting v%LOCAL_VER%.
    goto :launch_cleanup
)
call "%LIB%" sha256 "%ZIP%" GOT_SHA
if /i not "%GOT_SHA%"=="%PATCH_SHA%" (
    call "%LIB%" log ERROR "patch hash mismatch: got %GOT_SHA% expected %PATCH_SHA%"
    echo   The downloaded patch is corrupt or was tampered with. Nothing was changed.
    goto :launch_cleanup
)

set "STAGE=%TMPD%\stage"
mkdir "%STAGE%" >nul 2>&1
tar -xf "%ZIP%" -C "%STAGE%" >nul 2>&1
if not exist "%STAGE%\patch.txt" (
    call "%LIB%" log ERROR "patch archive has no patch.txt"
    echo   The patch archive is invalid. Nothing was changed.
    goto :launch_cleanup
)
call "%LIB%" readkv "%STAGE%\patch.txt" to_id NEW_ID
call "%LIB%" readkv "%STAGE%\patch.txt" to_version NEW_VER
if not defined NEW_ID goto :launch_cleanup

call :apply_patch
if errorlevel 1 (
    echo   Update failed. The previous version was restored.
    goto :launch_cleanup
)

echo.
echo   Updated to v%NEW_VER%.
call "%LIB%" log INFO "update applied, now %NEW_VER% id %NEW_ID%"
type nul >"%MODDIR%\.lastcheck"
goto :launch_cleanup

:too_old
echo.
echo   Your build v%LOCAL_VER% is too old for an in-place patch.
echo   Download the current installer once from:
echo     %IP_NOTES_URL%
echo   After that, every later update will be a small patch again.
call "%LIB%" log WARN "local build too old for patch, full install needed"
goto :launch_cleanup

rem ===========================================================================
rem  patch application
rem ===========================================================================
:apply_patch
call "%LIB%" log INFO "applying patch %PATCH_URL%"
set "BACKUP=%MODDIR%\BACKUPS\upd-%LOCAL_ID%-to-%NEW_ID%"
set "LIST=%STAGE%\files.sha256"

if not exist "%LIST%" (
    call "%LIB%" log ERROR "patch has no files.sha256"
    exit /b 1
)

rem -- 1. verify the staged files before touching the game
set /a BAD=0
for /f "usebackq tokens=1,* delims= " %%A in ("%LIST%") do (
    set "want=%%A"
    set "rel=%%B"
    if not "!rel:~0,1!"=="#" (
        call "%LIB%" sha256 "%STAGE%\files\!rel!" GOT
        if /i not "!GOT!"=="!want!" (
            set /a BAD+=1
            call "%LIB%" log ERROR "staged hash mismatch: !rel!"
        )
    )
)
if not "%BAD%"=="0" (
    call "%LIB%" log ERROR "%BAD% staged file(s) damaged"
    exit /b 1
)

rem -- 2. write-once backup of everything the patch touches
for /f "usebackq tokens=1,* delims= " %%A in ("%LIST%") do (
    set "rel=%%B"
    if not "!rel:~0,1!"=="#" call "%LIB%" backup_file "%GAMEDIR%" "!rel!" "%BACKUP%" >nul 2>&1
)

rem -- 3. copy
echo   Installing %NEW_VER% files...
robocopy "%STAGE%\files" "%GAMEDIR%" /E /NFL /NDL /NJH /NJS /NP /R:2 /W:1 >nul
if !ERRORLEVEL! GEQ 8 (
    call "%LIB%" log ERROR "robocopy failed with !ERRORLEVEL!"
    call :revert_patch
    exit /b 1
)

rem -- 4. deletions declared by the patch
if exist "%STAGE%\delete.txt" (
    for /f "usebackq delims=" %%R in ("%STAGE%\delete.txt") do (
        if not "%%R"=="" if exist "%GAMEDIR%\%%R" del /f /q "%GAMEDIR%\%%R" >nul 2>&1
    )
)

rem -- 5. re-verify from the game folder
set /a BAD=0
for /f "usebackq tokens=1,* delims= " %%A in ("%LIST%") do (
    set "want=%%A"
    set "rel=%%B"
    if not "!rel:~0,1!"=="#" (
        call "%LIB%" sha256 "%GAMEDIR%\!rel!" GOT
        if /i not "!GOT!"=="!want!" set /a BAD+=1
    )
)
if not "%BAD%"=="0" (
    call "%LIB%" log ERROR "%BAD% installed file(s) failed verification"
    call :revert_patch
    exit /b 1
)

rem -- 6. state
> "%MODDIR%\version.txt" (
    echo product=%IP_PRODUCT%
    echo version=%NEW_VER%
    echo version_id=%NEW_ID%
    echo backup=%BACKUP%
    echo installer=1.0.0
    echo last_check=0
)
> "%MODDIR%\version.json" (
    echo {
    echo   "product": "%IP_PRODUCT%",
    echo   "version": "%NEW_VER%",
    echo   "version_id": %NEW_ID%,
    echo   "backup": "%BACKUP:\=\\%",
    echo   "installer": "1.0.0"
    echo }
)
exit /b 0

:revert_patch
call "%LIB%" log ERROR "reverting patch from %BACKUP%"
for /f "usebackq tokens=1,* delims= " %%A in ("%LIST%") do (
    set "rel=%%B"
    if not "!rel:~0,1!"=="#" if exist "%BACKUP%\!rel!" copy /y "%BACKUP%\!rel!" "%GAMEDIR%\!rel!" >nul 2>&1
)
exit /b 0

rem ===========================================================================
rem  launch / exit
rem ===========================================================================
:launch_cleanup
if exist "%TMPD%" rd /s /q "%TMPD%" >nul 2>&1

:launch
if not exist "%GAMEDIR%\%IP_GAME_EXE%" goto :no_game
call "%LIB%" log INFO "starting game"
start "" /d "%GAMEDIR%" "%GAMEDIR%\%IP_GAME_EXE%"
endlocal & exit /b 0

:no_game
echo.
echo   Game executable not found in:
echo     %GAMEDIR%
echo   Expected: %IP_GAME_EXE%
echo.
echo   Move this ItalianPack folder back into the game directory,
echo   or reinstall with INSTALL.cmd.
echo.
pause
endlocal & exit /b 1
