@echo off
rem Needs Python 3 (python.org; tick "Add python.exe to PATH")
set "PY=python"
where py >nul 2>nul && set "PY=py -3"
set "M65SD=%~dp0..\m65sd.py"
rem Arrastra encima la imagen grande (.vhd o volcado de la SD del MEGA65): crea
rem MEGA65.vhd de 2 GB junto a este fichero con todos sus ficheros.
rem Drag a big image (.vhd or MEGA65 SD card dump) onto this file: it makes a
rem 2 GB MEGA65.vhd next to it with all its files. Other size: reducir_sd.bat IMAGE MB
set "IMG=%~dp0MEGA65.vhd"
set "MB=%~2"
if "%MB%"=="" set "MB=2048"
%PY% "%M65SD%" copy "%~1" "%IMG%" --size %MB%
pause
