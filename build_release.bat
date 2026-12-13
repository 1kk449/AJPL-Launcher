@echo off
chcp 65001 >nul
setlocal enabledelayedexpansion

rem ============================================================
rem  AJPL 一键构建并分发
rem  1) flutter build windows --release
rem  2) 清空并替换 ..\dist\AJPL
rem  3) 清理源码目录里的 build / .dart_tool / windows\flutter\ephemeral
rem
rem  用法：build_release.bat            构建完停一下看结果
rem        build_release.bat /silent   不停（给批处理链调用）
rem ============================================================

pushd "%~dp0" >nul

where flutter >nul 2>nul
if errorlevel 1 (
  echo 找不到 flutter，请确认 Flutter 的 bin 已加入 PATH。
  goto end_fail
)

echo =====================================
echo  AJPL 构建并分发
echo =====================================
echo.
echo [1/3] 构建 release（tree-shake-icons 已关闭）...
call flutter build windows --release --no-tree-shake-icons
if errorlevel 1 (
  echo.
  echo 构建失败，dist 保持原样。
  goto end_fail
)

echo.
echo [2/3] 替换 dist\AJPL ...
set "DST=%~dp0..\dist\AJPL"
if exist "%DST%" (
  rmdir /s /q "%DST%"
  if exist "%DST%" (
    echo 删除旧目录失败，可能程序还在运行。请先关掉 AJPL 再试。
    goto end_fail
  )
)
mkdir "%DST%"
xcopy "build\windows\x64\runner\Release\*" "%DST%" /E /I /Y /Q >nul
if errorlevel 1 (
  echo 复制产物失败。
  goto end_fail
)

echo.
echo [3/3] 清理源码缓存 ...
rmdir /s /q "build" 2>nul
rmdir /s /q ".dart_tool" 2>nul
rmdir /s /q "windows\flutter\ephemeral" 2>nul

echo.
echo 完成，产物在：%DST%
for %%f in ("%DST%\ajpl_launcher.exe") do echo   启动器：%%~nxf  %%~zf 字节
goto end_ok

:end_fail
set "FAILED=1"

:end_ok
popd >nul
if /i not "%~1"=="/silent" pause
if defined FAILED exit /b 1
exit /b 0