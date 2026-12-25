@echo off
rem Abre o jogo com a tela "Cheia" (guardada) no lugar da pausa. O seu save nao e usado.
cd /d "%~dp0..\.."
if not exist captures\debug\cheia\appdata mkdir captures\debug\cheia\appdata
set "APPDATA=%CD%\captures\debug\cheia\appdata"
start "" "Godot_v4.7.2-stable_win64.exe" --path . -s res://prototypes/cheia/jogar.gd -- --no-loading --no-countdown --panel --do "run ra 3; height 7 5"
