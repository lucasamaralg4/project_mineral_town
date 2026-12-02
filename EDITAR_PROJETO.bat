@echo off
title Abrir no Editor Godot - Harvest Moon FoMT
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

echo Abrindo o projeto no Godot Editor...
start "" "%GODOT_BIN%" --editor --path "%~dp0."
exit
