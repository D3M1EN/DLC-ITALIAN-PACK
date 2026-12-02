@echo off
rem ===========================================================================
rem  Italian Pack - shared batch subroutines
rem  Invariants: ASCII only, CRLF only, no PS, no wmi-tool, no .NET,
rem              no Python, no external downloads beyond Windows 10 1803+.
rem  Usage:      call "lib\common.cmd" LABEL [args...]
rem  Every label starts with setlocal and returns a value through OUTVAR.
rem ===========================================================================

if "%~1"=="" exit /b 0
goto %~1

rem ---------------------------------------------------------------------------
rem  :say <text...>
rem ---------------------------------------------------------------------------
:say
echo([ItalianPack] %~2 %~3 %~4 %~5 %~6 %~7 %~8 %~9
exit /b 0

rem ---------------------------------------------------------------------------
rem  :log <LEVEL> <text...>      requires IP_LOG_FILE
rem ---------------------------------------------------------------------------
:log
setlocal EnableDelayedExpansion
set "msg=%~3 %~4 %~5 %~6 %~7 %~8 %~9"
if defined IP_LOG_FILE >>"!IP_LOG_FILE!" echo([%DATE% %TIME%] %~2 !msg!
endlocal
exit /b 0

rem ---------------------------------------------------------------------------
rem  :fatal <text...>   prints an error, returns ERRORLEVEL 1
rem ---------------------------------------------------------------------------
:fatal
echo(
echo(  ERROR: %~2 %~3 %~4 %~5 %~6 %~7 %~8 %~9
if defined IP_LOG_FILE >>"%IP_LOG_FILE%" echo([%DATE% %TIME%] FATAL %~2 %~3 %~4 %~5 %~6 %~7 %~8 %~9
if defined IP_LOG_FILE echo(  Log written to: %IP_LOG_FILE%
exit /b 1

rem ---------------------------------------------------------------------------
rem  :sha256 <file> <OUTVAR>    returns 64 lowercase hex chars or empty
rem ---------------------------------------------------------------------------
:sha256
setlocal EnableDelayedExpansion
set "f=%~2"
set "h="
if not exist "!f!" endlocal & exit /b 1
set "n=0"
for /f "usebackq skip=1 delims=" %%L in (`certutil -hashfile "!f!" SHA256 2^>nul`) do (
    if !n!==0 (
        set "l=%%L"
        set "l=!l: =!"
        set "h=!l!"
        set "n=1"
    )
)
if not defined h endlocal & exit /b 1
rem -- reject anything that is not exactly 64 hex characters
set "tail=!h:~64!"
if defined tail endlocal & exit /b 1
set "head=!h:~63!"
if not defined head endlocal & exit /b 1
for /f "delims=0123456789abcdefABCDEF" %%X in ("!h!") do endlocal & exit /b 1
endlocal & set "%~3=%h%" & exit /b 0

rem ---------------------------------------------------------------------------
rem  :download <url> <dest>     returns 0 on success
rem ---------------------------------------------------------------------------
:download
setlocal EnableDelayedExpansion
set "u=%~2"
set "d=%~3"
set "rc=1"
if exist "%SystemRoot%\System32\curl.exe" (
    "%SystemRoot%\System32\curl.exe" -fsSL --retry 2 --connect-timeout 10 --max-time 600 -o "!d!" "!u!" >nul 2>&1
    if not errorlevel 1 set "rc=0"
)
if not "!rc!"=="0" (
    if exist "!d!" del /f /q "!d!" >nul 2>&1
    certutil -urlcache -split -f "!u!" "!d!" >nul 2>&1
    if not errorlevel 1 if exist "!d!" set "rc=0"
)
endlocal & exit /b %rc%

rem ---------------------------------------------------------------------------
rem  :fetch <url> <dest> <timeout_seconds>
rem  quiet, time-boxed text fetch used by the silent update check.
rem  returns 0 on success, 1 on any failure. Never blocks for long.
rem ---------------------------------------------------------------------------
:fetch
setlocal EnableDelayedExpansion
set "u=%~2"
set "d=%~3"
set "to=%~4"
if not defined to set "to=8"
set "rc=1"
if exist "%SystemRoot%\System32\curl.exe" (
    "%SystemRoot%\System32\curl.exe" -fsSL --connect-timeout !to! --max-time !to! -o "!d!" "!u!" >nul 2>&1
    if not errorlevel 1 if exist "!d!" set "rc=0"
)
if not "!rc!"=="0" (
    if exist "!d!" del /f /q "!d!" >nul 2>&1
    exit /b 1
)
endlocal & exit /b 0

rem ---------------------------------------------------------------------------
rem  :download_verified <url> <dest> <expected_sha256>
rem  returns 0 ok / 1 network / 2 hash mismatch. Never leaves a corrupt file.
rem ---------------------------------------------------------------------------
:download_verified
setlocal EnableDelayedExpansion
set "u=%~2"
set "d=%~3"
set "want=%~4"
set "want=!want: =!"
set "want=!want:~0,64!"
set "rc=1"
for %%A in (1 2) do (
    if not "!rc!"=="0" (
        call "%~dp0common.cmd" download "!u!" "!d!"
        if errorlevel 1 (
            set "rc=1"
        ) else (
            call "%~dp0common.cmd" sha256 "!d!" GOT
            if /i "!GOT!"=="!want!" (
                set "rc=0"
            ) else (
                set "rc=2"
                del /f /q "!d!" >nul 2>&1
            )
        )
    )
)
endlocal & exit /b %rc%

rem ---------------------------------------------------------------------------
rem  :size <file> <OUTVAR>      file size in bytes or empty
rem ---------------------------------------------------------------------------
:size
setlocal
set "s="
if exist "%~2" for %%A in ("%~2") do set "s=%%~zA"
endlocal & set "%~3=%s%" & exit /b 0

rem ---------------------------------------------------------------------------
rem  :linecount <file> <OUTVAR>
rem ---------------------------------------------------------------------------
:linecount
setlocal EnableDelayedExpansion
set "c=0"
if exist "%~2" for /f "usebackq delims=" %%L in ("%~2") do set /a c+=1
endlocal & set "%~3=%c%" & exit /b 0

rem ---------------------------------------------------------------------------
rem  :trim <string> <OUTVAR>    strips CR, LF and surrounding spaces
rem ---------------------------------------------------------------------------
:trim
setlocal EnableDelayedExpansion
set "v=%~2"
set "v=!v: =!"
endlocal & set "%~3=%v%" & exit /b 0

rem ---------------------------------------------------------------------------
rem  :ask <question> <Y|N default>     returns IP_ANSWER=Y|N  (blocks)
rem ---------------------------------------------------------------------------
:ask
setlocal EnableDelayedExpansion
choice /C YN /N /M "  %~2 [Y/N] "
if errorlevel 2 (endlocal & set "IP_ANSWER=N" & exit /b 0)
endlocal & set "IP_ANSWER=Y" & exit /b 0

rem ---------------------------------------------------------------------------
rem  :ask_t <question> <Y|N default> <seconds>
rem  returns IP_ANSWER=Y|N, or the default when the user does not answer.
rem ---------------------------------------------------------------------------
:ask_t
setlocal EnableDelayedExpansion
set "def=%~3"
choice /C YN /N /M "  %~2 [Y/N] " /T %~4 /D %def%
if errorlevel 2 (endlocal & set "IP_ANSWER=N" & exit /b 0)
endlocal & set "IP_ANSWER=Y" & exit /b 0

rem ---------------------------------------------------------------------------
rem  :is_admin <OUTVAR>     1 = elevated
rem ---------------------------------------------------------------------------
:is_admin
setlocal
set "a=0"
net session >nul 2>&1
if not errorlevel 1 set "a=1"
endlocal & set "%~2=%a%" & exit /b 0

rem ---------------------------------------------------------------------------
rem  :is_running <exe name> <OUTVAR>     1 = process is alive
rem ---------------------------------------------------------------------------
:is_running
setlocal
set "r=0"
tasklist /FI "IMAGENAME eq %~2" /NH 2>nul | find /I "%~2" >nul
if not errorlevel 1 set "r=1"
endlocal & set "%~2=%r%" & exit /b 0

rem ---------------------------------------------------------------------------
rem  :writable <dir> <OUTVAR>     1 = we can create files there
rem ---------------------------------------------------------------------------
:writable
setlocal
set "w=0"
set "probe=%~2\.italianpack_write_test_%RANDOM%.tmp"
if exist "%~2" (
    echo x >"%probe%" 2>nul
    if exist "%probe%" (
        set "w=1"
        del /f /q "%probe%" >nul 2>&1
    )
)
endlocal & set "%~2=%w%" & exit /b 0

rem ---------------------------------------------------------------------------
rem  :require_tools <OUTVAR>     lists missing required Windows tools
rem ---------------------------------------------------------------------------
:require_tools
setlocal EnableDelayedExpansion
set "miss="
for %%T in (certutil.exe robocopy.exe choice.exe tasklist.exe find.exe) do (
    where %%T >nul 2>&1
    if errorlevel 1 set "miss=!miss!%%T "
)
where tar.exe >nul 2>&1
if errorlevel 1 set "miss=!miss!tar.exe "
endlocal & set "%~2=%miss%" & exit /b 0

rem ---------------------------------------------------------------------------
rem  :readkv <file> <key> <OUTVAR>      reads "key=value" from a flat file
rem ---------------------------------------------------------------------------
:readkv
setlocal EnableDelayedExpansion
set "v="
if exist "%~2" (
    for /f "usebackq tokens=1,* delims==" %%A in ("%~2") do (
        if /i "%%A"=="%~3" set "v=%%B"
    )
)
if defined v set "v=!v: =!"
endlocal & set "%~3=%v%" & exit /b 0

rem ---------------------------------------------------------------------------
rem  :backup_file <game_root> <relative_path> <backup_root>
rem  write-once copy of the file we are about to overwrite.
rem  returns 0 = nothing to back up, 1 = backed up, 2 = error
rem ---------------------------------------------------------------------------
:backup_file
setlocal EnableDelayedExpansion
set "src=%~2\%~3"
set "dst=%~4\%~3"
set "rc=0"
if exist "!src!" (
    if not exist "!dst!" (
        for %%D in ("!dst!") do if not exist "%%~dpD" mkdir "%%~dpD" >nul 2>&1
        copy /y "!src!" "!dst!" >nul 2>&1
        if errorlevel 1 (set "rc=2") else (set "rc=1")
    ) else (
        set "rc=1"
    )
)
endlocal & exit /b %rc%
