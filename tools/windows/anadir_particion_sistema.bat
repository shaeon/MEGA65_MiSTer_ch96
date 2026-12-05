@echo off
rem Needs Python 3 (python.org; tick "Add python.exe to PATH")
set "PY=python"
where py >/dev/null 2>/dev/null && set "PY=py -3"
set "M65SD=%~dp0..\m65sd.py"
rem Arrastra encima una imagen (.vhd) hecha con una version anterior de m65sd:
rem le anade la particion de sistema del MEGA65, para que se apliquen los
rem ajustes de la utilidad de configuracion (PAL/NTSC, etc.).
rem Drag an image (.vhd) made by an older m65sd onto this file: it adds the
rem MEGA65 system partition, so the configuration utility settings apply.
%PY% "%M65SD%" syspart "%~1"
pause
