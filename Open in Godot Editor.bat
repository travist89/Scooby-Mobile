@echo off
setlocal

set "PROJECT_DIR=%~dp0"
if "%PROJECT_DIR:~-1%"=="\" set "PROJECT_DIR=%PROJECT_DIR:~0,-1%"

set "GODOT_EXE="
if exist "C:\Tools\Godot\Godot_v4.6.1-stable_win64.exe" (
    set "GODOT_EXE=C:\Tools\Godot\Godot_v4.6.1-stable_win64.exe"
) else if exist "C:\Tools\Godot\godot.cmd" (
    set "GODOT_EXE=C:\Tools\Godot\godot.cmd"
) else (
    for /f "delims=" %%G in ('where godot 2^>nul') do if not defined GODOT_EXE set "GODOT_EXE=%%G"
)

if not defined GODOT_EXE (
    echo [ERROR] Could not find Godot 4.6.1.
    echo Expected C:\Tools\Godot\Godot_v4.6.1-stable_win64.exe or godot on PATH.
    pause
    exit /b 1
)

if not exist "%PROJECT_DIR%\project.godot" (
    echo [ERROR] project.godot not found in "%PROJECT_DIR%".
    pause
    exit /b 1
)

start "" "%GODOT_EXE%" --editor --path "%PROJECT_DIR%"
exit /b 0
