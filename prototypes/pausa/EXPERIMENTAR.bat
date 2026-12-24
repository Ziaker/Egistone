@echo off
rem Abre o jogo com as cinco pausas em teste. Teclas 1 a 5 trocam a opcao, 0 e a pausa de hoje. O seu save nao e usado.
cd /d "%~dp0..\.."
if not exist captures\debug\pausa\appdata mkdir captures\debug\pausa\appdata
set "APPDATA=%CD%\captures\debug\pausa\appdata"
start "" "Godot_v4.7.2-stable_win64.exe" --path . -s res://prototypes/pausa/jogar.gd -- --no-loading --no-countdown --panel --do "run ra 3; height 7 5"
