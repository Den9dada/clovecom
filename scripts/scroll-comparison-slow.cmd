@echo off
setlocal
chcp 65001 >nul
if exist "%~dp0滚动对比.cmd" goto packaged
if exist "%~dp0scroll-comparison.cmd" goto source
echo 请完整解压对比包，保留「滚动对比.cmd」。
pause
exit /b 1
:packaged
"%~dp0滚动对比.cmd" slow
:source
"%~dp0scroll-comparison.cmd" slow
