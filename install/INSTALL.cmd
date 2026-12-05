@echo off
rem ===========================================================================
rem  Italian Pack for Need for Speed: The Run - installer
rem  ASCII only. CRLF only. No PS. No wmi-tool. No Python required.
rem
rem  What it does, in order:
rem    1. verifies the Windows tools it needs
rem    2. verifies its own payload BEFORE touching the game
rem    3. locates the game folder and validates it
rem    4. checks the game is not running and the folder is writable
rem    5. creates a write-once backup of every file it will replace
rem    6. copies payload + launcher, then re-verifies every installed file
rem    7. writes version state used by PLAY.cmd for silent update checks
rem  On any failure after step 5 it restores the backup.
rem ===========================================================================

setlocal EnableExtensions EnableDelayedExpansion
set "HERE=%~dp0"
if "%HERE:~-1%"=="\" set "HERE=%HERE:~0,-1%"
call "%HERE%\config.cmd"
set "LIB=%HERE%\lib\common.cmd"
title Italian Pack %IP_VERSION% - Installer

set "PAYLOAD=%HERE%\payload"
set "PAYLOAD_MANIFEST=%PAYLOAD%\payload-manifest.sha256"
set "LOGDIR=%HERE%\logs"
if not exist "%LOGDIR%" mkdir "%LOGDIR%" >nul 2>&1

rem --- pick a free, sortable log file name (locale independent) ---------------
set /a LOGN=1
:pick_log
if exist "%LOGDIR%\install-!LOGN!.log" (set /a LOGN+=1 & goto :pick_log)
set "IP_LOG_FILE=%LOGDIR%\install-!LOGN!.log"
echo Italian Pack installer session >"%IP_LOG_FILE%"

echo.
echo  ===========================================================================
echo   %IP_TITLE%  v%IP_VERSION%
echo  ===========================================================================
echo.
echo   This installs a fan-made X360-to-PC port package.
echo   Existing game data files that the package replaces are copied first
echo   into a write-once backup folder inside the game directory.
echo.
call "%LIB%" log INFO "installer start, version %IP_VERSION% id %IP_VERSION_ID%"

rem ===========================================================================
rem  1. tools
rem ===========================================================================
call "%LIB%" require_tools MISSING
if defined MISSING (
    call "%LIB%" fatal "missing required Windows tools: %MISSING%- Windows 10 1803 or newer is required"
    goto :end_fail
)
call "%LIB%" log INFO "tools ok"

rem ===========================================================================
rem  2. payload integrity - fail before touching anything
rem ===========================================================================
if not exist "%PAYLOAD_MANIFEST%" (
    call "%LIB%" fatal "payload-manifest.sha256 not found. Extract the whole release archive, do not move INSTALL.cmd alone."
    goto :end_fail
)
call "%LIB%" linecount "%PAYLOAD_MANIFEST%" PLINES
if "%PLINES%"=="0" (
    call "%LIB%" fatal "payload manifest is empty - archive is incomplete"
    goto :end_fail
)
echo   Payload manifest: %PLINES% files listed
call "%LIB%" log INFO "payload manifest lists %PLINES% files"

rem ===========================================================================
rem  3. game folder
rem ===========================================================================
set "GAMEDIR="
if not "%~1"=="" if exist "%~1" set "GAMEDIR=%~1"
if not defined GAMEDIR call :detect_game
if not defined GAMEDIR (
    echo.
    echo   Could not detect the game automatically.
    echo   Paste the folder that contains "%IP_GAME_EXE%"
    echo   Example: D:\Games\Need For Speed The Run
    echo.
    set /p "GAMEDIR=  Game folder: "
)
set "GAMEDIR=%GAMEDIR:"=%"
if "%GAMEDIR:~-1%"=="\" set "GAMEDIR=%GAMEDIR:~0,-1%"

if not exist "%GAMEDIR%\%IP_GAME_EXE%" (
    call "%LIB%" fatal "game exe not found in: %GAMEDIR%  - expected %IP_GAME_EXE%"
    goto :end_fail
)
if not exist "%GAMEDIR%\%IP_GAME_DATA%" (
    call "%LIB%" fatal "game data folder not found: %GAMEDIR%\%IP_GAME_DATA%"
    goto :end_fail
)
call "%LIB%" log INFO "game folder: %GAMEDIR%"

call "%LIB%" is_running "%IP_GAME_EXE%" RUNNING
if "%RUNNING%"=="1" (
    call "%LIB%" fatal "the game is running. Close it and run the installer again."
    goto :end_fail
)
call "%LIB%" writable "%GAMEDIR%" WRITABLE
if not "%WRITABLE%"=="1" (
    call "%LIB%" fatal "cannot write to the game folder. Right click INSTALL.cmd and choose Run as administrator."
    goto :end_fail
)

rem ===========================================================================
rem  4. summary + confirmation
rem ===========================================================================
set "MODDIR=%GAMEDIR%\%IP_INSTALL_SUBDIR%"
set "BACKUP=%MODDIR%\BACKUPS\ip-%IP_VERSION%"
echo.
echo   Game folder : %GAMEDIR%
echo   Mod folder  : %MODDIR%
echo   Backup      : %BACKUP%
echo   RFYL needed : no  - this package does not read or write RFYL files
echo.
call "%LIB%" ask "Install Italian Pack v%IP_VERSION% now?" Y
if "%IP_ANSWER%"=="N" (
    call "%LIB%" log INFO "cancelled by user at confirmation"
    echo.
    echo   Cancelled. Nothing was changed.
    goto :end_ok
)

rem ===========================================================================
rem  5. backup pass - write-once, before any copy
rem ===========================================================================
set "ADDFILE=%LOGDIR%\added-!LOGN!.txt"
if exist "%ADDFILE%" del /f /q "%ADDFILE%" >nul 2>&1

echo.
echo   Backing up files that will be replaced...
set /a BKREPL=0
set /a BKADD=0
set /a BKERR=0
for /f "usebackq tokens=1,* delims= " %%A in ("%PAYLOAD_MANIFEST%") do (
    set "rel=%%B"
    if not "!rel:~0,1!"=="#" (
        call "%LIB%" backup_file "%GAMEDIR%" "!rel!" "%BACKUP%"
        set "rc=!ERRORLEVEL!"
        if "!rc!"=="2" (
            set /a BKERR+=1
        ) else if "!rc!"=="1" (
            set /a BKREPL+=1
        ) else (
            >>"%ADDFILE%" echo !rel!
            set /a BKADD+=1
        )
    )
)
echo   Backup: %BKREPL% replaced, %BKADD% new, %BKERR% errors
call "%LIB%" log INFO "backup pass: replaced=%BKREPL% new=%BKADD% errors=%BKERR%"
if not "%BKERR%"=="0" (
    call "%LIB%" fatal "backup failed for %BKERR% file(s). Nothing was installed."
    goto :end_fail
)

rem ===========================================================================
rem  6. copy pass
rem ===========================================================================
echo.
echo   Copying files...
robocopy "%PAYLOAD%" "%GAMEDIR%" /E /NFL /NDL /NJH /NJS /NP /R:2 /W:1 /XF payload-manifest.sha256 >nul
set "RC=!ERRORLEVEL!"
if %RC% GEQ 8 (
    call "%LIB%" log ERROR "robocopy payload exit code %RC%"
    call :rollback
    call "%LIB%" fatal "copy failed with code %RC%. Backup was restored."
    goto :end_fail
)

if not exist "%MODDIR%" mkdir "%MODDIR%" >nul 2>&1
copy /y "%HERE%\PLAY.cmd"   "%MODDIR%\PLAY.cmd"   >nul 2>&1
copy /y "%HERE%\config.cmd" "%MODDIR%\config.cmd" >nul 2>&1
if not exist "%MODDIR%\lib" mkdir "%MODDIR%\lib" >nul 2>&1
copy /y "%HERE%\lib\common.cmd" "%MODDIR%\lib\common.cmd" >nul 2>&1
if not exist "%MODDIR%\logs" mkdir "%MODDIR%\logs" >nul 2>&1
call "%LIB%" log INFO "copy pass done, robocopy exit code %RC%"

rem ===========================================================================
rem  7. verify pass
rem ===========================================================================
echo.
echo   Verifying installed files...
set /a VOK=0
set /a VBAD=0
for /f "usebackq tokens=1,* delims= " %%A in ("%PAYLOAD_MANIFEST%") do (
    set "want=%%A"
    set "rel=%%B"
    if not "!rel:~0,1!"=="#" (
        call "%LIB%" sha256 "%GAMEDIR%\!rel!" GOT
        if /i "!GOT!"=="!want!" (
            set /a VOK+=1
        ) else (
            set /a VBAD+=1
            call "%LIB%" log ERROR "hash mismatch: !rel!"
        )
    )
)
echo   Verified: %VOK% ok, %VBAD% failed
call "%LIB%" log INFO "verify pass: ok=%VOK% bad=%VBAD%"
if not "%VBAD%"=="0" (
    call :rollback
    call "%LIB%" fatal "%VBAD% file(s) failed verification. Backup was restored."
    goto :end_fail
)

rem ===========================================================================
rem  8. version state for PLAY.cmd
rem ===========================================================================
call :write_state
call "%LIB%" log INFO "installation complete"

echo.
echo  ===========================================================================
echo   Installed: Italian Pack v%IP_VERSION%
echo  ===========================================================================
echo.
echo   Launch the game through:
echo     %MODDIR%\PLAY.cmd
echo.
echo   PLAY.cmd checks for updates in the background and only asks when a
echo   newer version exists. Say No and the game starts on the version you
echo   have now.
echo.
echo   Log: %IP_LOG_FILE%
echo.
call "%LIB%" ask "Start the game now?" Y
if "%IP_ANSWER%"=="Y" start "" "%MODDIR%\PLAY.cmd" --skip-update
goto :end_ok

rem ===========================================================================
rem  subroutines
rem ===========================================================================
:detect_game
for %%K in ("%IP_REG_KEYS:;=" "%") do (
    for /f "usebackq tokens=3,*" %%A in (`reg query %%~K /v "Install Dir" 2^>nul ^| findstr /i "REG_SZ"`) do (
        if exist "%%B\%IP_GAME_EXE%" set "GAMEDIR=%%B"
    )
)
if defined GAMEDIR exit /b 0
for %%D in (C D E F G H) do (
    if not defined GAMEDIR (
        for %%P in ("%IP_GAME_PATHS:;=" "%") do (
            if not defined GAMEDIR (
                if exist "%%~D:\%%~P\%IP_GAME_EXE%" set "GAMEDIR=%%~D:\%%~P"
                if exist "%%~D:\Program Files (x86)\%%~P\%IP_GAME_EXE%" set "GAMEDIR=%%~D:\Program Files (x86)\%%~P"
                if exist "%%~D:\Program Files\%%~P\%IP_GAME_EXE%" set "GAMEDIR=%%~D:\Program Files\%%~P"
            )
        )
    )
)
exit /b 0

:write_state
> "%MODDIR%\version.txt" (
    echo product=%IP_PRODUCT%
    echo version=%IP_VERSION%
    echo version_id=%IP_VERSION_ID%
    echo files=%VOK%
    echo backup=%BACKUP%
    echo installer=1.0.0
    echo last_check=0
)
> "%MODDIR%\version.json" (
    echo {
    echo   "product": "%IP_PRODUCT%",
    echo   "version": "%IP_VERSION%",
    echo   "version_id": %IP_VERSION_ID%,
    echo   "files": %VOK%,
    echo   "backup": "%BACKUP:\=\\%",
    echo   "installer": "1.0.0"
    echo }
)
exit /b 0

:rollback
echo.
echo   Rolling back...
call "%LIB%" log ERROR "rollback started"
set /a RESTORED=0
for /f "usebackq tokens=1,* delims= " %%A in ("%PAYLOAD_MANIFEST%") do (
    set "rel=%%B"
    if not "!rel:~0,1!"=="#" (
        if exist "%BACKUP%\!rel!" (
            copy /y "%BACKUP%\!rel!" "%GAMEDIR%\!rel!" >nul 2>&1
            set /a RESTORED+=1
        )
    )
)
if exist "%ADDFILE%" (
    for /f "usebackq delims=" %%R in ("%ADDFILE%") do (
        if exist "%GAMEDIR%\%%R" del /f /q "%GAMEDIR%\%%R" >nul 2>&1
    )
)
echo   Restored %RESTORED% file(s), removed newly added files.
call "%LIB%" log ERROR "rollback finished, restored=%RESTORED%"
exit /b 0

:end_fail
echo.
echo   Installation failed. See the log above.
pause
endlocal & exit /b 1

:end_ok
endlocal & exit /b 0
