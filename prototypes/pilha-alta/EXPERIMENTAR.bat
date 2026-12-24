@echo off
rem Abre o jogo com os tres avisos de pilha alta em teste. Teclas 1, 2 e 3 trocam a opcao, 0 volta ao aviso de hoje. Aqui a partida nao acaba no topo. O seu save nao e usado.
cd /d "%~dp0..\.."
if not exist captures\debug\pilha-alta\jogar mkdir captures\debug\pilha-alta\jogar
set "APPDATA=%CD%\captures\debug\pilha-alta\jogar"
start "" "Godot_v4.7.2-stable_win64.exe" --path . -s res://prototypes/pilha-alta/jogar.gd -- --no-loading --no-countdown --panel --do "run ra 3; waves off; god on; board ....../....../....../....2./....2./.3323./401542/123045/540312/012453/453120/120534"
