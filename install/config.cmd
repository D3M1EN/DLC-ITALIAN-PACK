@echo off
rem ===========================================================================
rem  Italian Pack - shared configuration
rem  ASCII only. CRLF only. No PS. No wmi-tool. No Python.
rem  This file is the ONLY place with product/paths/URLs hardcoded.
rem ===========================================================================

rem --- product identity -------------------------------------------------------
set "IP_PRODUCT=italian-pack"
set "IP_TITLE=Italian Pack for NFS: The Run"
set "IP_VERSION=14.4.0"
set "IP_VERSION_ID=140400"

rem --- where the mod lives inside the game folder -----------------------------
set "IP_INSTALL_SUBDIR=ItalianPack"
set "IP_GAME_EXE=Need For Speed The Run.exe"
set "IP_GAME_DATA=Data\Win32"

rem --- game folder detection --------------------------------------------------
rem  Relative candidates under each drive root and under the Program Files dirs.
set "IP_GAME_PATHS=Electronic Arts\Need For Speed(TM) The Run;EA Games\Need For Speed(TM) The Run;Origin Games\Need For Speed(TM) The Run;Steam\steamapps\common\Need for Speed The Run;Games\Need For Speed The Run"
set "IP_REG_KEYS=HKLM\SOFTWARE\WOW6432Node\Electronic Arts\Need for Speed(TM) The Run;HKLM\SOFTWARE\Electronic Arts\Need for Speed(TM) The Run"

rem --- update channel ---------------------------------------------------------
rem  Raw release assets only: no GitHub API, therefore no API rate limits.
set "IP_BASE_URL=https://github.com/D3M1EN/DLC-ITALIAN-PACK"
set "IP_UPDATE_URL=%IP_BASE_URL%/releases/latest/download/latest.txt"
set "IP_NOTES_URL=%IP_BASE_URL%/releases"
set "IP_UPDATE_TIMEOUT=8"
set "IP_UPDATE_COOLDOWN_HOURS=6"

rem --- compatibility ----------------------------------------------------------
rem  0 = this product must never require Race For Your Life (RFYL) to be installed
set "IP_REQUIRE_RFYL=0"
set "IP_MIN_VERSION_ID=140000"

rem --- housekeeping -----------------------------------------------------------
rem  Junk that must never be installed, packaged or left behind.
set "IP_JUNK=Thumbs.db;desktop.ini;.DS_Store;__pycache__;*.pyc;*.bak;*.old;*.tmp;*.log"
