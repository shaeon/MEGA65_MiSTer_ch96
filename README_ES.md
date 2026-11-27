# MEGA65 para MiSTer

Port del core del [MEGA65](https://mega65.org) a la MiSTer (DE10-Nano).

**Estado: en desarrollo.** Arranca la OpenROM y la ROM del MEGA65 (BASIC 65)
desde una imagen de tarjeta SD, con teclado, joysticks, RAM attic, el reloj de
la MiSTer y discos D81 montados desde el menú de la MiSTer. Los detalles
técnicos del port están en el [README en inglés](README.md).

## Uso

### Ficheros

En `/media/fat/games/MEGA65/`:

- Una imagen de tarjeta SD (`.vhd`) con los ficheros de la carpeta
  `sdcard-files` de una versión del MEGA65 (`MEGA65.ROM` si la tienes,
  `BANNER.M65`, `FREEZER.M65`, `*.D81`...). Ver *Imagen de la tarjeta SD*.
- Si quieres, imágenes D81 para montar como unidad 8.

Si la imagen se llama `boot.vhd` se monta sola al cargar el core. Sin imagen,
el core arranca con la OpenROM libre. La ROM (`MEGA65.ROM`) la carga el
hypervisor desde la imagen, como en la máquina real; no se incluye porque
tiene copyright.

Las versiones del core del MEGA65 (con su carpeta `sdcard-files`) y la ROM
están en el [Filehost del MEGA65](https://files.mega65.org). Vienen en `.7z`:
hay que descomprimirlas antes.

### Menú

| Opción | Qué hace |
|---|---|
| Mount SD card | La imagen de la tarjeta SD (la tarjeta interna del MEGA65) |
| Drive 8 (D81) | Un D81 en la disquetera (unidad 8). Mientras está montado sustituye a la imagen que el MEGA65 tuviera en la unidad 0, como un disco metido en la disquetera de verdad; al desmontarlo la unidad queda vacía. Los ficheros de solo lectura son discos protegidos contra escritura. Necesita que también esté montada la imagen SD. |
| Aspect ratio, Swap Joysticks | Proporción de pantalla e intercambio de joysticks |
| Reset | Como el botón de reset |

### Teclado

| MEGA65 | Teclado de PC |
|---|---|
| RUN/STOP | Esc |
| RESTORE | Re Pág (mantenerla ~1 s abre el Freezer) |
| C= / MEGA | Tecla Windows |
| ALT | Alt |
| NO SCROLL | Bloq Despl |
| HELP | Pausa |
| CLR/HOME | Inicio |
| £ | Insert |
| ↑ | Supr |
| F9 - F14 | F9, F11, F12 |
| ESC | Impr Pant |

Los números del teclado numérico son el joystick 1.

### Comandos de disco de BASIC 65

| | |
|---|---|
| `DIR` | Directorio del disco de la unidad 8 (`DIR U9` para la 9) |
| `DLOAD "NOMBRE"` | Cargar un programa (`*` vale de comodín: `DLOAD "ATT*"`) |
| `RUN` | Ejecutar el programa cargado |
| `RUN "NOMBRE"` | Cargar y ejecutar |
| `BOOT` | Arrancar el disco (ejecuta `AUTOBOOT.C65`) |
| `MOUNT "DISCO.D81"` | Montar un D81 que esté dentro de la imagen SD (ROMs recientes) |
| `GO64` | Modo C64; luego `LOAD "*",8,1` y `RUN` |
| `MONITOR` | Monitor de código máquina |

El Freezer (mantener RESTORE) también cambia el disco de la unidad 8 por
cualquier D81 de la imagen SD: pulsa `0`, elige la imagen y vuelve con `F3`.
Necesita `FREEZER.M65` y la partición de sistema del MEGA65 (una tarjeta
preparada en un MEGA65 de verdad tiene las dos cosas; las imágenes que crea
`m65sd.py` no tienen la partición de sistema).

### Imagen de la tarjeta SD

`tools/m65sd.py` (Python 3, sin más dependencias) crea y modifica las imágenes
sin tener que montarlas:

```
python3 tools/m65sd.py create MEGA65.vhd sdcard-files/ MEGA65.ROM   # imagen nueva de 512 MB
python3 tools/m65sd.py ls  MEGA65.vhd                             # ver los ficheros
python3 tools/m65sd.py add MEGA65.vhd JUEGO.D81 DEMO.D81          # añadir / reemplazar
python3 tools/m65sd.py rm  MEGA65.vhd DEMO.D81                    # borrar
python3 tools/m65sd.py get MEGA65.vhd MEGA65.D81                  # sacar un fichero
python3 tools/m65sd.py footer tarjeta.img                         # para poder abrirla en Windows
```

Se le pueden dar ficheros, carpetas o `.zip` (por ejemplo el zip de una
versión). Los ficheros se guardan seguidos, que es lo que necesita el MEGA65
para montar D81, y con nombres 8.3 (los largos se acortan y se avisa). En
Windows, `tools/windows/` tiene `crear_sd.bat`, `anadir_a_sd.bat` y
`ver_sd.bat`: se arrastran los ficheros encima y trabajan con el `MEGA65.vhd`
que esté junto a ellos (hace falta Python 3 de python.org). Las imágenes
llevan además el pie VHD, así que Windows también puede abrirlas con doble
clic para copiar ficheros a mano.

### Prueba de la RAM attic

`tools/attictest/ATTIC.D81` (móntalo como unidad 8) tiene `ATTICTEST`, que
escribe y relee bloques de 256 bytes en cada uno de los 8 MB de la RAM attic
y muestra el resultado:

```
DLOAD "ATTICTEST"
RUN
```

## Compilar

```
git clone --recursive https://github.com/shaeon/MEGA65_MiSTer
```

y compilar `MEGA65.qpf` con Quartus 17.0 (Lite) como cualquier core de
MiSTer (la síntesis necesita unos 6-7 GB de RAM y tarda unos 45 minutos). Los
cores ya compilados están en `releases/`. GitHub Actions
(`.github/workflows/build.yml`) compila el core en cada subida y deja el RBF en
la pestaña *Actions*; con una etiqueta `v*` crea además una Release.

Las fuentes del MEGA65 no se copian: son el submódulo `rtl/mega65-core`, la
rama `mister` del fork [shaeon/mega65-core](https://github.com/shaeon/mega65-core),
con pequeños cambios pensados para poder subirlos al proyecto original (los
puertos y parámetros nuevos tienen valores por defecto, así que las placas del
MEGA65 compilan igual). Más detalles en el [README en inglés](README.md).

## Chameleon96

La versión para la Chameleon96 (512 MB de DDR3, Template_MiSTer_ch96 de Manuel
Teira) está en [shaeon/MEGA65_MiSTer_ch96](https://github.com/shaeon/MEGA65_MiSTer_ch96).
Sigue a este repositorio y genera `MEGA65_AAAAMMDD_ch96.rbf`; allí la RAM attic
es de 64 MB, en la dirección $10000000 de la DDR3, dentro de los 256 MB que
el Linux de la Chameleon96 reserva para la FPGA.

## Créditos

- Core MEGA65: Paul Gardner-Stephen y el equipo del MEGA65.
- SID: rampa069 (verilog-mos-sid).
- Port anterior a Altera que abrió el camino: benitoss (Mega65_Altera).
- Framework de MiSTer: Sorgelig y los colaboradores de MiSTer.
- Port: Shaeon (Carlos Palmero).

Este port se ha hecho con la ayuda de Claude (Anthropic).
