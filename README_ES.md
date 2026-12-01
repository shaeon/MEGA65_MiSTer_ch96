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
| CRT scanlines | *MEGA65 setting* deja la emulación CRT del VIC-IV ($D054.5) como la pone el MEGA65 (activada, salvo que se cambie); *Off* quita las scanlines diga lo que diga $D054.5. El MEGA65 solo aplica lo que se guarda en la utilidad de configuración si la SD tiene partición de sistema del MEGA65, y las imágenes hechas con `m65sd.py` no la tienen, así que esta es la forma de quitarlas siempre |
| Reset | Como el botón de reset |
| Reset to utility menu | Reset con ALT pulsada 3 s, que en la máquina real es ALT al encenderla: el menú de utilidades (configuración, formateo de la SD, etc.). También vale mantener ALT (o las dos SHIFT) en un reset normal. En el MEGA65 el hipervisor desactiva el menú de utilidades en cuanto arranca el BASIC hasta el siguiente apagado; aquí sigue disponible, porque en MiSTer un reset es lo más parecido a apagar y encender. El menú ofrece *Configure MEGA65* y *Keyboard test* (guardados en la RAM de color, como en el MEGA65; el formateador de la SD no se incluye, para eso está `tools/m65sd.py`). La ROM, el BASIC 65 (texto de 80x50) y muchos programas pisan esa zona, así que el hipervisor guarda una copia en la RAM attic ($8FF0800, en el primer arranque tras cargar el core) y la repone al entrar en el menú de utilidades |

### Teclado

| MEGA65 | Teclado de PC |
|---|---|
| RUN/STOP | Esc |
| RESTORE | Re Pág (mantenerla ~1 s abre el Freezer) |
| C= / MEGA | Tecla Windows |
| ALT | Alt |
| NO SCROLL | Fin (Bloq Despl lo usa MiSTer) |
| HELP | Pausa |
| CLR/HOME | Inicio |
| £ | Insert |
| ↑ | Supr |
| F9 - F14 | F9, F11, F10 (F12 abre el OSD) |
| ESC | Av Pág (Impr Pant la usa MiSTer para las capturas) |

Las teclas van por posición, no por lo que pone en ellas. Con un teclado
español, además: º → ←, ' → +, ¡ → −, ` → @, + → *, Ñ → :, ´ → ;, Ç → =,
- → /. F2, F4, F6 y F8 son Mayús + F1, F3, F5 y F7, como en el MEGA65.

Teclado numérico: 7, 9, 1 y 3 son arriba, izquierda, abajo y derecha del
joystick 1, 0 es su disparo y 5 el disparo del joystick 2. **Bloq Num** es
también HELP y además cambia los cursores entre cursores y joystick 2: si los
cursores dejan de funcionar, pulsa Bloq Num otra vez.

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
python3 tools/m65sd.py copy grande.vhd MEGA65.vhd --size 2048     # los mismos ficheros en una imagen nueva de 2 GB
```

Para reducir una imagen (por ejemplo un volcado de una SD de 8 GB a 2 GB),
`copy` crea una nueva del tamaño indicado con todos los ficheros de la vieja.
Cortar el fichero no sirve: la tabla de particiones y la FAT describen el
tamaño completo y los ficheros pueden estar en cualquier parte. El tamaño que
se indica es el de los datos; el pie VHD de 512 bytes va detrás (2048 MB dan
un fichero de 2.147.484.160 bytes). Si la SD de MiSTer está en FAT32 y no en
exFAT, no pases de 4095 MB.

Se le pueden dar ficheros, carpetas o `.zip` (por ejemplo el zip de una
versión). Los ficheros se guardan seguidos, que es lo que necesita el MEGA65
para montar D81, y con nombres 8.3 (los largos se acortan y se avisa). En
Windows, `tools/windows/` tiene `crear_sd.bat`, `anadir_a_sd.bat`,
`ver_sd.bat` y `reducir_sd.bat` (se arrastra encima una imagen grande y deja un
`MEGA65.vhd` de 2 GB): se arrastran los ficheros encima y trabajan con el `MEGA65.vhd`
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

`tools/atticben/ATTICBEN.D81` tiene `ATTICBEN`, que mide el tiempo por acceso
(ns, con el bucle) leyendo seguido, cada 8 bytes, cada 64 bytes, al azar por
4 MB y escribiendo, en la chip RAM (como referencia) y en la attic, y muestra
qué controlador lleva el core (`DDR3R` o `SDRAM`):

```
DLOAD "ATTICBEN"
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

## RAM attic: DDR3 o SDRAM

La RAM de expansión ("attic") del MEGA65, en $8000000, va normalmente en la
DDR3 (`rtl/port/ddr3_attic.vhd`), así que no hace falta placa SDRAM: 64 MB en
la dirección $30000000 de la DDR3 en la DE10-Nano y en $10000000 en la
Chameleon96.

El controlador de la DDR3 va a 81 MHz (el reloj de `slow_devices`). Una
lectura que no está en la caché trae de una vez el bloque de 64 bytes que la
rodea con una ráfaga de la DDR3 (8 palabras, más o menos lo que cuesta una
sola) a una caché de bloques de 1 KB, y contesta en cuanto llega la palabra
pedida; si llega otro fallo mientras aún entra el resto del bloque, su ráfaga
se pide en ese momento. Las escrituras van a la DDR3 y actualizan también la
caché. Las lecturas seguidas (DMA, datos de música) van unas tres veces más
rápido que con una lectura de la DDR3 por acceso. `MEGA65_DDR3_162=1` pone el
controlador a 162 MHz (experimental: un 10-20 % menos por acceso en
simulación; Quartus necesita `set_global_assignment -name SEED 2` para cumplir
tiempos).

También puede ir en la placa SDRAM de MiSTer, con el controlador de SDRAM del
propio MEGA65 (`rtl/port/sdram_controller.vhd`), añadiendo a `MEGA65.qsf`:

```
set_global_assignment -name VERILOG_MACRO "MEGA65_ATTIC_SDRAM=1"
```

La SDRAM va a 81 MHz, el reloj de `slow_devices` (las placas del MEGA65 usan
162 MHz, pero muchas placas SDRAM de MiSTer fallan por encima de 120-130 MHz);
`MEGA65_SDRAM_162=1` la pone a 162 MHz. Dos arreglos en el controlador: una
petición que llegaba justo después de un refresco, o en el mismo ciclo que la
precarga de una línea, se podía perder (y una lectura perdida deja colgada la
CPU).

Con la SDRAM la RAM attic es de 32 MB, que tienen todas las placas SDRAM de
MiSTer (valen las de 32, 64 y 128 MB). El controlador está ajustado como lo
hizo Benitoss para la Poseidon y la NeptUNO (commit c1ada0b de Mega65_Altera):
la SDRAM se inicializa al arrancar (200 µs a 162 MHz, 400 a 81, y ocho refrescos), columnas de 9
bits, reloj de la SDRAM a 180 grados y la caché de la CPU para la attic
apagada ($D7FE.2), con $D7FE.4 = 1. A diferencia de su versión, el intervalo
de refresco se queda en 7,8 µs (8K refrescos cada 64 ms, lo que piden tanto la
W9825G6KH como la AS4C16M16SA), y A9 va a 0 en los comandos de columna para
que las placas de 64 y 128 MB no vean un bit de columna suelto.

`MEGA65_SDRAM_READ_WAIT` (0, 1 o 2) añade ciclos de espera entre la orden de
lectura y el primer dato. 0 es el valor de Benitoss; la placa de MiSTer tiene
pistas más largas, así que si falla la prueba de la attic prueba con 1 y luego
con 2 (2 es lo que usan las placas del MEGA65).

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
