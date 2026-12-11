@echo off
chcp 65001 >nul
echo =====================================
echo AJPL Launcher Git 提交推送
echo =====================================
echo.

git status
echo.
echo 即将添加所有改动文件
pause

git add .
git commit -m "feat: 初始化开源提交，增加编译脚本、清理项目"
git push origin main

echo.
echo 推送完成，请去 GitHub 网页查看
pause