@echo off
rem Needs Python 3 (python.org; tick "Add python.exe to PATH")
set "PY=python"
where py >nul 2>nul && set "PY=py -3"
set "M65SD=%~dp0..\m65sd.py"
rem Arrastra encima una imagen (.vhd) hecha con una version anterior de m65sd:
rem le anade al final una particion de sistema del MEGA65 con 16 ranuras para
rem el Freezer (16 MB), y asi tambien se aplican los ajustes de la utilidad de
rem configuracion (PAL/NTSC, etc.).
rem Drag an image (.vhd) made by an older m65sd onto this file: it adds a
rem MEGA65 system partition with 16 Freezer slots (16 MB) at its end, so the
rem configuration utility settings apply too.
%PY% "%M65SD%" syspart "%~1" --slots 16
pause
