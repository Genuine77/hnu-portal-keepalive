@echo off
chcp 936 >nul 2>&1
setlocal EnableExtensions
title IPv6 体检与修复

set "HERE=%~dp0"
set "PS1=%HERE%ipv6-doctor.ps1"
set "LOG=%HERE%ipv6-doctor.log"

if not exist "%PS1%" (
    echo.
    echo   [错误] 找不到 ipv6-doctor.ps1
    echo   请把 bat 和 ps1 放在同一个文件夹里。
    echo.
    pause
    exit /b 3
)

rem ==================== 管理员自提权 ====================
rem 修复动作（重装绑定 / 重启网卡 / 清 ND 缓存）都需要管理员权限。
net session >nul 2>&1
if errorlevel 1 (
    echo   正在请求管理员权限，请在弹出的窗口点"是"...
    if "%~1"=="" (
        powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs" >nul 2>&1
    ) else (
        powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -ArgumentList '%*' -Verb RunAs" >nul 2>&1
    )
    exit /b
)

rem ==================== 带参数时直接透传 ====================
if not "%~1"=="" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%PS1%" %*
    exit /b %errorlevel%
)

:menu
cls
echo ============================================================
echo               Windows IPv6 体检与修复  v2.0
echo ============================================================
echo.
echo    1. 只体检，不改任何设置        ^(建议先跑这个^)
echo    2. 体检并按需修复              ^(自动判断该动哪一层^)
echo    3. 体检 + 修复 + 重启浏览器
echo    4. 查看上次日志
echo    5. 退出
echo.
echo ------------------------------------------------------------
echo   适用：校园网 / 家庭宽带，Win8 及以上
echo   原则：先证明哪一层坏了，再决定动谁
echo   不会一上来就重装协议栈，也不改注册表
echo ------------------------------------------------------------
echo.
set "CH="
set /p "CH=  请选择 [1-5]: "

if "%CH%"=="1" goto diag
if "%CH%"=="2" goto fix
if "%CH%"=="3" goto fixbrowser
if "%CH%"=="4" goto showlog
if "%CH%"=="5" exit /b 0
goto menu

:diag
cls
powershell -NoProfile -ExecutionPolicy Bypass -File "%PS1%" -Diag -NoWait
goto menu

:fix
cls
powershell -NoProfile -ExecutionPolicy Bypass -File "%PS1%" -Fix -NoWait
goto menu

:fixbrowser
cls
powershell -NoProfile -ExecutionPolicy Bypass -File "%PS1%" -Fix -NoWait -RestartBrowser
goto menu

:showlog
cls
echo ==================== 日志 ====================
echo  %LOG%
echo.
if exist "%LOG%" (
    type "%LOG%"
) else (
    echo   还没有日志，先跑一次体检吧。
)
echo.
pause
goto menu
