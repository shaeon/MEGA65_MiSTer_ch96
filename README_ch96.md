# MEGA65 para Chameleon96

*English summary below.*

Este repositorio es la versión para la **Chameleon96** (Cyclone V SoC
5CSEBA6U19I7, 512 MB de DDR3) del core MEGA65 de
[shaeon/MEGA65_MiSTer](https://github.com/shaeon/MEGA65_MiSTer). La máquina
es la misma: este repositorio lleva todo el de la DE10-Nano más la capa de la
placa. Los `README.md` y `README_ES.md` son los del repositorio principal y
explican el core (ficheros de la SD, menú, teclado, comandos de BASIC 65,
herramientas); este fichero solo cubre lo propio de la Chameleon96.

## Ficheros

El RBF se llama `MEGA65_AAAAMMDD_ch96.rbf`, con el sufijo al final como los
demás cores de la Chameleon96, y está en `releases/`. En `releases/` solo hay
RBF de la Chameleon96: los de la DE10-Nano se quitan al sincronizar.

La SD (`games/MEGA65/boot.vhd` o la imagen que se monte desde el menú) y los
D81 son los mismos que en MiSTer.

## Qué cambia respecto a la DE10-Nano

### Memoria

La DE10-Nano tiene 1 GB de DDR3 y el core pone la RAM attic (la RAM de
expansión del MEGA65, en $8000000) en una ventana de 64 MB en $30000000. La
Chameleon96 tiene la mitad, 512 MB, y esa dirección no existe.

El Linux de la Chameleon96 (device tree de teiram/linux-socfpga, rama
`chameleon96`) solo usa los primeros 256 MB: de $10000000 a $1FFFFFFF es
`reserved-memory` con `no-map`, para la FPGA. Dentro de esa zona:

| Dirección | Tamaño | Quién la usa |
|---|---|---|
| $10000000 | 64 MB | **RAM attic del MEGA65** (es la ventana que usa el ao486 en su core) |
| $1B800000 | | Disquete GCR del C64 (solo en ese core) |
| $1C000000 | 16 MB | Búferes de rotación de pantalla (`arcade_video.v`, solo cores que la usan; el tercero comparte $1D000000) |
| $1D000000 | 8 MB | Framebuffer de Linux / Main_MiSTer |
| $1E800000 | 24 MB | Búferes del escalador; carga de ficheros por DDR3 (`fpga_mem`) |
| $1FF00000 | | Buzones de red de algunos cores |
| $1FFFF000 | 4 KB | Buzón entre Main_MiSTer y el core |

Así que la RAM attic ocupa **64 MB a partir de $10000000**, igual que en la
DE10-Nano: ni Linux ni Main_MiSTer tocan esa zona mientras está cargado este
core.

Se elige en `MEGA65_ch96.qsf` con dos macros que lee `MEGA65.sv`:

```
set_global_assignment -name VERILOG_MACRO "MEGA65_ATTIC_BASE_MB=256"
set_global_assignment -name VERILOG_MACRO "MEGA65_ATTIC_SIZE_LOG2=26"
```

Sin ellas (en la DE10-Nano) son 768 MB ($30000000) y 2^26 (64 MB): solo cambia
la base.

La Chameleon96 no tiene SDRAM, pero el core no la necesita: la RAM attic va en
la DDR3 y el resto de la memoria del MEGA65 (384 KB de chip RAM, ROM, colour
RAM) está en la FPGA.

### Framework

`sys/` es el framework de MiSTer para la Chameleon96 de Manuel Teira,
[teiram/Template_MiSTer_ch96](https://github.com/teiram/Template_MiSTer_ch96),
copiado tal cual. Sobre el framework de MiSTer añade:

- `sys/ch96_top.sv`, que envuelve `sys_top` en los pines de la placa: vídeo
  RGB565 al TDA19988 (HDMI), audio I2S, I2C del HDMI, LEDs, ventilador y las
  dos PSRAM QSPI del bus *loan I/O* del HPS.
- Los 50 MHz salen del HPS (`h2f_user1_clk`), porque la placa no tiene
  oscilador en la FPGA.
- Los búferes del escalador (0x1E800000) y de la rotación de pantalla
  (0x1C000000) caben en los 512 MB.
- HDMI a 720p, sin ALSA (`MISTER_DISABLE_ALSA`).
- Puertos `PSRAM_*`, `PSRAM2_*` y `CLK_100M` para el core (este core no los
  usa).
- Revisión de Quartus `MEGA65_ch96` (`MEGA65_ch96.qpf/.qsf/.sdc`), sacada de
  su `Template_ch96`, con `sys/pins_ch96.tcl` y `sys/hps_ch96.tcl`. `sys.qip`
  no incluye `sys_top.sdc`: la Chameleon96 usa `MEGA65_ch96.sdc`, y
  `files.qip` añade `MEGA65.sdc` con las restricciones del core.

La máquina (`rtl/`, el submódulo `rtl/mega65-core` y `MEGA65.sv`) es la misma
que en la DE10-Nano.

### Actualizar el framework

- Si Manuel actualiza Template_MiSTer_ch96, se copia su `sys/` entero aquí.
- Si MiSTer actualiza su framework, se actualiza `sys/` en el repositorio
  principal; aquí llega con la sincronización, y si choca con los cambios de
  Manuel se resuelve a mano o se espera a que Manuel saque su versión.

## Sincronización con el repositorio principal

`.github/workflows/sync.yml` se ejecuta cada noche (03:23 UTC) y se puede
lanzar a mano desde *Actions > Sync > Run workflow*:

1. Trae `main` de shaeon/MEGA65_MiSTer y lo mezcla con `main` (los
   submódulos se mezclan como cualquier otro fichero: si el principal cambia
   la versión de `rtl/mega65-core`, aquí también).
2. Los conflictos en `releases/` se resuelven solos quitando el fichero.
3. Quita de `releases/` todo RBF que no termine en `_ch96.rbf`.
4. Sube el resultado y lanza la compilación (`build_ch96.yml`).

Si hay un conflicto en otro fichero (lo normal sería en `sys/`), el workflow
para y el resumen de la ejecución dice qué ficheros son. Se resuelve a mano:

```
git remote add upstream https://github.com/shaeon/MEGA65_MiSTer.git
git fetch upstream
git merge upstream/main
# resolver los conflictos manteniendo los cambios de la Chameleon96
git rm releases/MEGA65_*[0-9].rbf     # si ha entrado algún RBF de la DE10-Nano
git commit
git push
```

El `build.yml` del repositorio principal viene en la sincronización pero aquí
no se ejecuta (solo corre en shaeon/MEGA65_MiSTer).

## Compilación

`.github/workflows/build_ch96.yml` compila `MEGA65_ch96` con Quartus 17.0
(`raetro/quartus:17.0`), descargando los submódulos:

- En cada push a `main` (o al lanzarlo a mano o desde la sincronización)
  compila, deja el RBF y los informes en *Actions* y guarda
  `releases/MEGA65_AAAAMMDD_ch96.rbf` con un commit. Tarda alrededor de una
  hora.
- Al subir una etiqueta `v*` crea una Release con el RBF.
- En los pull requests solo compila.

En local:

```
git clone --recursive https://github.com/shaeon/MEGA65_MiSTer_ch96
```

y abrir `MEGA65_ch96.qpf` en Quartus Prime Lite 17.0.

Con Quartus 17.0.2 y el framework de Template_MiSTer_ch96: 33.235 de 41.910
ALMs (79 %), 541 de 553 bloques M10K (98 %) y 106 de 112 DSP. Todos los
relojes tienen holgura positiva menos el de 162 MHz del core (−0,13 ns en el
modelo lento, el mismo camino que en la DE10-Nano, −0,47 ns allí).

## Créditos

- Core MEGA65: el equipo del MEGA65 (MEGA, Paul Gardner-Stephen y
  colaboradores), [MEGA65/mega65-core](https://github.com/MEGA65/mega65-core).
- Port a MiSTer: Shaeon (Carlos Palmero), a partir del port a Altera de
  Benitoss. Ver `README_ES.md`.
- Framework de MiSTer para la Chameleon96: Manuel Teira (teiram),
  [Template_MiSTer_ch96](https://github.com/teiram/Template_MiSTer_ch96).
- Primer port a la Chameleon96: Maverick (Maverick-Shark).
- Documentación de la placa: Manuel Teira (teiram),
  [chameleon96-workbench](https://github.com/teiram/chameleon96-workbench).

---

## English summary

Chameleon96 build of the MEGA65 core from
[shaeon/MEGA65_MiSTer](https://github.com/shaeon/MEGA65_MiSTer). The machine
is unchanged; `sys/` is Manuel Teira's Chameleon96 MiSTer framework
([Template_MiSTer_ch96](https://github.com/teiram/Template_MiSTer_ch96)),
plus the `MEGA65_ch96` Quartus revision.

- **Memory:** the Chameleon96 has 512 MB of DDR3 (half of the DE10-Nano).
  Its Linux device tree keeps $10000000-$1FFFFFFF for the FPGA (no-map).
  The attic RAM is 64 MB at $10000000, as on the DE10-Nano, clear of the
  rotation buffers ($1C000000), the Linux framebuffer ($1D000000) and the
  scaler ($1E800000). Set with the `MEGA65_ATTIC_BASE_MB=256` and
  `MEGA65_ATTIC_SIZE_LOG2=26` macros in `MEGA65_ch96.qsf`. No SDRAM is needed.
- RBF files: `releases/MEGA65_YYYYMMDD_ch96.rbf` (Chameleon96 only).
- `sync.yml` merges the main repository every night, drops non-`_ch96` RBF
  files and starts `build_ch96.yml`. Other conflicts stop the workflow and are
  listed in the run summary.
- `build_ch96.yml` builds with Quartus 17.0 (with submodules), commits the
  RBF to `releases/` on `main` and creates a release for `v*` tags.

Built with Claude (Anthropic).
