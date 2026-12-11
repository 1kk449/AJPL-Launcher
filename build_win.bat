@echo off
REM AJPL Windows 发布构建
REM 注意：当前使用的 Flutter SDK（3.47-candidate）的 --tree-shake-icons
REM 会误裁新引入的 Material 图标（表现为图标空白），因此这里显式关闭图标裁剪。

cd /d "%~dp0"

REM 如果 flutter 不在 PATH 中，把下面两行的 flutter 换成 SDK 的绝对路径
REM analyze 只作提示：项目里有 info 级 lint（trailing comma 等），不作为构建失败条件
call flutter analyze --no-pub lib

call flutter build windows --release --no-tree-shake-icons
if errorlevel 1 goto :failed

echo.
echo 构建完成：build\windows\x64\runner\Release
pause
exit /b 0

:failed
echo.
echo 构建失败，请查看上方输出。
pause
exit /b 1