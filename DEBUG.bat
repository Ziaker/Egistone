@echo off
rem Abre o jogo com o painel de debug ao lado (docs\debug-tools.md). O seu save nunca e alterado.
rem Uso: DEBUG.bat                      (titulo)
rem      DEBUG.bat --mine               (com uma copia do seu perfil)
rem      DEBUG.bat "run anubis 8"       (ja roda comandos)
setlocal enabledelayedexpansion
cd /d "%~dp0"
python -c "import sys" >nul 2>nul
if !errorlevel! equ 0 (
	python tools\debug\dbg.py play %*
) else (
	Godot_v4.7.2-stable_win64.exe --path . -s res://tools/debug/play.gd -- --fresh --no-loading --no-countdown --panel
)
