@echo off
REM ============================================================
REM  AJPL Windows release build
REM
REM  Icon tree-shaking is disabled on purpose: the Flutter SDK
REM  used by this project (3.47-candidate) strips newly used
REM  Material icons, which makes them render as blank boxes.
REM
REM  Flutter lookup order:
REM    1. %AJPL_FLUTTER%  (full path to flutter.bat)
REM    2. flutter in PATH
REM ============================================================

setlocal
cd /d "%~dp0"

if defined AJPL_FLUTTER goto :custom

echo [1/2] flutter analyze
call flutter analyze --no-pub lib

echo [2/2] flutter build windows
call flutter build windows --release --no-tree-shake-icons
if errorlevel 1 goto :failed
goto :done

:custom
echo Using AJPL_FLUTTER=%AJPL_FLUTTER%
echo [1/2] flutter analyze
call "%AJPL_FLUTTER%" analyze --no-pub lib

echo [2/2] flutter build windows
call "%AJPL_FLUTTER%" build windows --release --no-tree-shake-icons
if errorlevel 1 goto :failed
goto :done

:failed
echo.
echo BUILD FAILED - see output above.
pause
exit /b 1

:done
echo.
echo Build finished: build\windows\x64\runner\Release
pause
exit /b 0