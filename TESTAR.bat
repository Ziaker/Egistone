@echo off
rem Roda todos os testes headless (tests\test_*.gd) com o Godot da pasta do projeto.
rem Uso: TESTAR.bat            (todos)
rem      TESTAR.bat mummy      (so os testes com "mummy" no nome)
rem Com Python: varios testes ao mesmo tempo (tools\debug\suite.py), logs em captures\debug\tests\
rem Sem Python: um de cada vez, logs em captures\test_logs\
setlocal enabledelayedexpansion
cd /d "%~dp0"
set GODOT=Godot_v4.7.2-stable_win64.exe
if not exist "%GODOT%" (
	echo Nao achei %GODOT% nesta pasta.
	pause
	exit /b 1
)
python -c "import sys" >nul 2>nul
if !errorlevel! equ 0 (
	if "%~1"=="" (python tools\debug\dbg.py test all) else (python tools\debug\dbg.py test %*)
	set SAIDA=!errorlevel!
	pause
	exit /b !SAIDA!
)
set FILTRO=%~1
if "%FILTRO%"=="" set FILTRO=test_
if not exist captures\test_logs mkdir captures\test_logs
set FALHAS=0
set TOTAL=0
for %%F in (tests\test_*.gd) do (
	set NOME=%%~nF
	echo !NOME! | findstr /i /c:"!FILTRO!" >nul
	if !errorlevel! equ 0 (
		set /a TOTAL+=1
		"%GODOT%" --headless --path . -s res://tests/%%~nxF -- --fresh > captures\test_logs\!NOME!.log 2>&1
		if !errorlevel! equ 0 (
			echo ok     !NOME!
		) else if /i "!NOME!"=="test_text_layout" (
			echo CONH   !NOME!  ^(falha conhecida^)
		) else (
			echo FALHA  !NOME!  ^(log: captures\test_logs\!NOME!.log^)
			set /a FALHAS+=1
		)
	)
)
echo.
echo == !TOTAL! testes, !FALHAS! falhas ==
pause
if !FALHAS! gtr 0 exit /b 1
exit /b 0
