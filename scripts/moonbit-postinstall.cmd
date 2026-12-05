@echo off
rem mise postinstall hook for MoonBit: fill the standard library (lib\core) into
rem the mise toolchain dir. The official archive only ships bin/ + lib/runtime;
rem cores/core-<version>.zip holds the core sources, and `moon` refuses to build
rem without lib\core\moon.mod.
rem
rem IMPORTANT: keep this file ASCII-only. cmd.exe parses batch files in the OEM
rem code page, so UTF-8 comments here break line parsing on a GBK console.
rem
rem $MISE_TOOL_INSTALL_PATH is set by mise; fall back to the current directory.
setlocal EnableExtensions EnableDelayedExpansion

set "DEST=%MISE_TOOL_INSTALL_PATH%"
if "%DEST%"=="" set "DEST=%CD%"
set "VER=%MOONBIT_VERSION%"
if "%VER%"=="" for %%I in ("%DEST%") do set "VER=%%~nxI"

rem urlencode: '+' becomes '%2B' (write %% in batch, expand lazily)
set "VER_ENC=!VER:+=%%2B!"

set "DEBUG_LOG=%~dp0..\mise_postinstall.log"
> "%DEBUG_LOG%" echo dest=%DEST%
>>"%DEBUG_LOG%" echo version=%VER%
>>"%DEBUG_LOG%" echo cwd=%CD%

if not exist "%DEST%\lib" mkdir "%DEST%\lib"
if not exist "%DEST%\lib" (
  >>"%DEBUG_LOG%" echo ERROR: cannot create "%DEST%\lib"
  exit /b 1
)

set "ZIP=%TEMP%\moonbit-core-%RANDOM%.zip"
set "CORE_URL=https://cli.moonbitlang.com/cores/core-%VER_ENC%.zip"
>>"%DEBUG_LOG%" echo download=%CORE_URL%
curl.exe -fsSL --output "%ZIP%" "%CORE_URL%"
if errorlevel 1 (
  >>"%DEBUG_LOG%" echo ERROR: download failed
  exit /b 1
)

tar.exe -xf "%ZIP%" -C "%DEST%\lib"
if errorlevel 1 (
  >>"%DEBUG_LOG%" echo ERROR: extraction failed
  del /q "%ZIP%" 2>nul
  exit /b 1
)
del /q "%ZIP%" 2>nul

if not exist "%DEST%\lib\core\moon.mod" (
  >>"%DEBUG_LOG%" echo ERROR: core\moon.mod missing after extraction
  exit /b 1
)

rem Seed the mooncakes registry index into MOON_HOME (= install dir), so that
rem `moon check` can resolve dependencies without a separate `moon update`.
if not exist "%DEST%\registry\" (
  set "MOON_HOME=%DEST%"
  >>"%DEBUG_LOG%" echo registry: running moon update
  "%DEST%\bin\moon.exe" update
  if errorlevel 1 (
    >>"%DEBUG_LOG%" echo ERROR: moon update failed
    exit /b 1
  )
)

>>"%DEBUG_LOG%" echo OK
exit /b 0
