@echo off
title Harvest Moon: Friends of Mineral Town
cd /d "%~dp0"

set "GODOT_BIN=D:\Programas\Godot\Godot.exe"

if not exist "%GODOT_BIN%" (
    echo ===================================================
    echo  [ERRO] Godot nao encontrado em:
    echo  %GODOT_BIN%
    echo ===================================================
    pause
    exit /b 1
)

echo Iniciando Harvest Moon: Friends of Mineral Town...
start "" "%GODOT_BIN%" --path "%~dp0."
exit
