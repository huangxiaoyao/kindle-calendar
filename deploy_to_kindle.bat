@echo off
setlocal
chcp 65001 >nul
title Kindle Douban Calendar Deploy
python "%~dp0deploy_to_kindle.py" %*
if errorlevel 1 (
    echo.
    echo [Hint] If python is not found, install Python 3 from https://www.python.org/ and check "Add to PATH".
    py -3 "%~dp0deploy_to_kindle.py" %*
)
pause
