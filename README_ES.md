# MEGA65 para MiSTer

Port del core del [MEGA65](https://mega65.org) a la MiSTer (DE10-Nano).

**Estado: en desarrollo.** Arranca la OpenROM y la ROM del MEGA65 (BASIC 65)
desde una imagen de tarjeta SD, con teclado, joysticks, ratón, puerto serie, RAM attic, el reloj de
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

Los `sdcard-files` tienen que corresponder a la versión del core: cada versión
del MEGA65 (0.96, 0.97, 0.98...) tiene los suyos, y los de otras versiones no
funcionan bien con este core. Este core sigue la **versión 0.97**: cógelos del
[core MEGA65 R6 0.97](https://files.mega65.org?id=5fddec06-abc1-46a8-8990-342c8d84e11f)
del Filehost del MEGA65 (viene en `.7z`: hay que descomprimirlo antes). El
enlace al [último core](https://files.mega65.org/?id=CoreMEGA65R6norom) apunta
siempre a la versión más reciente, que puede ser más nueva que la que admite
este core.

La ROM tiene copyright y no se incluye. Con un MEGA65, copia su `MEGA65.ROM`.
Sin él, el equipo del MEGA65 publica en el Filehost ficheros de diferencias
(`.BDF`) que convierten la ROM original del Commodore 65 (`911001.bin`, que se
encuentra en internet) en una ROM del MEGA65 con `bspatch`
(`bspatch 911001.bin MEGA65.ROM 920xxx.BDF`); usa el de la versión de ROM de
la versión del core.

### Menú

| Opción | Qué hace |
|---|---|
| Mount SD card | La imagen de la tarjeta SD (la tarjeta interna del MEGA65) |
| Drive 8 (D81) | Un D81 en la disquetera (unidad 8). Mientras está montado sustituye a la imagen que el MEGA65 tuviera en la unidad 0, como un disco metido en la disquetera de verdad; al desmontarlo la unidad queda vacía. Los ficheros de solo lectura son discos protegidos contra escritura. Necesita que también esté montada la imagen SD. |
| Aspect ratio, Swap Joysticks | Proporción de pantalla e intercambio de joysticks. El botón de disparo se puede reasignar en *Define joystick buttons* del MiSTer (por defecto: A) |
| Botones del joystick | *Fire* (por defecto A) es el botón de disparo del joystick. *Fire 2* y *Fire 3* (por defecto B y X) son el segundo y tercer botón de los joysticks C64 de dos y tres botones, leídos en POT X y POT Y (un botón pulsado da un valor bajo); funcionan en un puerto de control sin el ratón |
| Mouse (1351) | El ratón USB como un ratón Commodore 1351 en el puerto de control 1 (por defecto) o 2, u *Off*. El botón izquierdo es el disparo y el derecho es arriba del joystick, como en un 1351; en BASIC 65, `MOUSE ON` muestra un puntero que lo sigue |
| CRT scanlines | *MEGA65* deja la emulación CRT del VIC-IV ($D054.5) como la pone el MEGA65 (activada, salvo que se cambie); *Off* quita las scanlines diga lo que diga $D054.5. Es la forma de quitarlas diga lo que diga la configuración del MEGA65 |
| I/O board SD | *On* conecta la ranura SD de la placa de E/S de MiSTer al MEGA65 como su microSD externa (ver [Tarjeta SD de la placa de E/S](#tarjeta-sd-de-la-placa-de-es)). Desactivada por defecto; se aplica en el siguiente reset |
| Keyboard, PC layout | *Positional* (por defecto) pone cada tecla del PC en la tecla del MEGA65 que está en el mismo sitio. *Symbolic* escribe lo que pone en la tecla del PC, según el *PC layout* elegido (US, UK, German o Spanish): ver [Teclado](#teclado) |
| Reset | Como el botón de reset |
| Reset to utility menu | Reset con ALT pulsada 3 s, que en la máquina real es ALT al encenderla: el menú de utilidades (configuración, formateo de la SD, etc.). También vale mantener ALT (o las dos SHIFT) en un reset normal. En el MEGA65 el hipervisor desactiva el menú de utilidades en cuanto arranca el BASIC hasta el siguiente apagado; aquí sigue disponible, porque en MiSTer un reset es lo más parecido a apagar y encender. El menú ofrece *Configure MEGA65*, *SDCARD FDISK+FORMAT UTILITY* y *Keyboard test*, comprimidos con exomizer en la RAM de color, como en el MEGA65. El FDISK pregunta qué tarjeta usar: la interna (bus 0) es la imagen VHD montada y la externa (bus 1) es la tarjeta de la placa de E/S, si la opción *I/O board SD* está activada; borra todo lo que haya en la tarjeta elegida después de escribir DELETE EVERYTHING. La ROM, el BASIC 65 (texto de 80x50) y muchos programas pisan esa zona, así que el hipervisor guarda una copia en la RAM attic ($8FF0800, en el primer arranque tras cargar el core) y la repone al entrar en el menú de utilidades |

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

Con *Keyboard: Positional* las teclas van por posición, no por lo que pone en
ellas. Con un teclado español, además: º → ←, ' → +, ¡ → −, ` → @, + → *,
Ñ → :, ´ → ;, Ç → =, - → /. F2, F4, F6 y F8 son Mayús + F1, F3, F5 y F7, como
en el MEGA65.

Con *Keyboard: Symbolic* las teclas de símbolos escriben lo que pone en ellas
según el *PC layout* del OSD (US, UK, German o Spanish): con *Spanish*,
AltGr+2 da @, Mayús+7 da /, Mayús+0 da = y ' da '. El core suelta o pulsa
Mayús alrededor de esas teclas según lo necesite el MEGA65, y retiene la
siguiente tecla 20 ms para que el MEGA65 vea antes el cambio de Mayús. Con
*German* y *Spanish*, AltGr elige los símbolos que tiene en las teclas (@, #,
[, ], \) y no hace de ALT. Los símbolos que el MEGA65 no tiene (ñ, ç, ¡, ¿,
{, }, |, ~) no escriben nada. Letras, números, teclas de función y las de la
tabla de arriba funcionan igual que en *Positional*. Para juegos que leen la
matriz del teclado directamente es mejor *Positional*.

Teclado numérico: 7, 9, 1 y 3 son arriba, izquierda, abajo y derecha del
joystick 1, 0 es su disparo y 5 el disparo del joystick 2. **Bloq Num** es
también HELP y además cambia los cursores entre cursores y joystick 2: si los
cursores dejan de funcionar, pulsa Bloq Num otra vez.

### Red

Con `MEGA65_NET` (ver abajo), el controlador Ethernet del MEGA65 ($D6E0-$D6EF) funciona a través de
[MiSTer NetBridge](https://github.com/shaeon/MiSTer_NetBridge) (de James
Gill): un programa en el Linux de MiSTer pasa las tramas entre una pequeña
zona de la DDR3 y el puerto de red de la DE10-Nano, así que el MEGA65 es una
máquina más en tu red. Instala el programa y actívalo como explica su README
(menú Scripts: *netbridge*); si no está en marcha, el core funciona igual,
sin red. La dirección MAC es la que pone el software del MEGA65.

El PHY virtual guarda dos tramas de envío y una de recepción de 1536 bytes en
lógica (los bloques de memoria de la FPGA están todos ocupados). La red está
**desactivada** en las versiones publicadas: NetBridge no forma parte del
framework oficial de MiSTer, así que se queda fuera hasta que haya algo así en
él. Para compilar el core con ella (unos 3.500 ALM más), añade
`set_global_assignment -name VERILOG_MACRO "MEGA65_NET=1"` a `MEGA65.qsf`.
GitHub Actions también compila esta versión en cada subida
(`MEGA65_NET_AAAAMMDD.rbf`, en la pestaña *Actions*, no en las versiones
publicadas).

### Puerto serie

La UART del C65 (`$D600`-`$D609`) está conectada a la UART de la MiSTer. Elige
un *UART mode* en la página System del OSD (por ejemplo *Modem* para BBS por
telnet) y su *Baud* (de 300 a 38400). La ROM del MEGA65 no tiene driver RS-232
(`OPEN 2,2` da DEVICE NOT PRESENT), así que los programas usan los registros
directamente:

| Registro | |
|---|---|
| `$D600` | dato: escribir para enviar, leer para recoger el byte recibido |
| `$D601` | estado: bit 0 byte recibido, 1 desbordamiento, 3 error de trama, 6 listo para enviar |
| `$D602` | control: 192 = envío y recepción activos, 8 bits, sin paridad |
| `$D603`/`$D604` | divisor, byte bajo/alto |
| `$D609` | 0 = el divisor cuenta ciclos de 81 MHz (baudios = 81000000 / (divisor + 1)), 1 (por defecto) = ciclos de 443,4 kHz |

Por ejemplo, 38400 baudios es `POKE 54793,0` y divisor 2108 (`POKE 54787,60` y
`POKE 54788,8`); 9600 es 8437 (`POKE 54787,245` y `POKE 54788,32`). El BASIC es
demasiado lento para leer todos los bytes a 38400; para recibir hace falta una
rutina en código máquina.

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
Necesita `FREEZER.M65` (y sus programas auxiliares, de los `sdcard-files` de
una versión del MEGA65) y una partición de sistema con ranuras de congelación,
donde se guarda el programa congelado. Una tarjeta preparada en un MEGA65 de
verdad tiene las dos cosas; a una imagen hecha con `m65sd.py` se le añaden las
ranuras con `m65sd.py syspart IMAGEN --slots 16` (ver abajo).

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
python3 tools/m65sd.py syspart vieja.vhd                          # añadir la partición de sistema a una imagen anterior
python3 tools/m65sd.py syspart MEGA65.vhd --slots 16              # añadir 16 ranuras de congelación (1 MB cada una) para el Freezer
```

`syspart --slots` pone al final de la imagen una partición de sistema nueva
con las ranuras (el fichero crece 1 MB por ranura, más o menos) y deja como
están la partición FAT32 y sus ficheros.

Las imágenes nuevas llevan una partición de sistema del MEGA65 mínima (tipo
$41, solo con la cabecera `MEGA65SYS00`) entre el sector de configuración
(sector 1) y la partición FAT32, como una tarjeta preparada por el MEGA65: el
hipervisor original solo aplica lo que se guarda en la utilidad de
configuración (PAL/NTSC, emulación CRT, audio...) si la encuentra. `syspart`
la añade a las imágenes hechas con versiones anteriores
(`anadir_particion_sistema.bat` en Windows), y `copy` conserva los ajustes de
la imagen vieja. Además, el hipervisor de este core los aplica aunque no haya
partición de sistema, y si no hay ajustes arranca en PAL (el original arranca
en NTSC hasta leer la configuración). Tampoco pasa ya a NTSC al entrar en el
menú de utilidades (lo hacía para que el menú se viera en cualquier monitor;
el escalador de MiSTer acepta los dos).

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

### Tarjeta SD de la placa de E/S

Con **I/O board SD** activada, la ranura SD de la placa de E/S de MiSTer pasa
a ser la microSD externa del MEGA65 (bus 1 de la tarjeta SD), y la imagen
montada sigue siendo la SD interna (bus 0). Funciona como en un MEGA65 de
verdad con una tarjeta en la ranura microSD trasera: el hipervisor usa el bus
1 siempre que haya una tarjeta que responda ("USING SDCARD BUS 1" al
arrancar), y si no, la imagen. El MEGA65 habla con la tarjeta directamente
por SPI, a la misma velocidad que en la máquina real, así que su contenido se
puede actualizar sacándola y llenándola en un ordenador, como la de un
MEGA65 de verdad.

- La tarjeta tiene que estar preparada como una del MEGA65: SDHC (4 GB o más),
  FAT32, con `MEGA65.ROM` y los ficheros de la versión, y una partición de
  sistema con ranuras para el Freezer. Una tarjeta formateada con el FDISK del
  MEGA65 lo tiene todo; también una tarjeta con una imagen hecha con
  `m65sd.py` (`create` y luego `syspart --slots 16`) grabada sector a sector
  (Win32 Disk Imager, balenaEtcher, `dd`...).
- La opción viene desactivada porque el hipervisor arranca de cualquier
  tarjeta que encuentre en el bus 1: con la tarjeta de otro core en la
  ranura, el MEGA65 no arrancaría de su imagen.
- Se aplica en el siguiente reset, que es cuando el hipervisor elige la
  tarjeta.
- Necesita la ranura SD de la placa de E/S; sin ella, la opción no hace nada.
- El MEGA65 escribe en la tarjeta (ajustes, el Freezer, imágenes de disco),
  como en la máquina real: guarda copia de lo que tenga de valor.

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
(`.github/workflows/build.yml`) compila el core en cada subida, con y sin red,
y deja los RBF en la pestaña *Actions*; con una etiqueta `v*` crea además una
Release con el que no lleva red.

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
el Linux de la Chameleon96 reserva para la FPGA. La Chameleon96 no tiene ranura SD
secundaria, así que su compilación define `MEGA65_NO_IOSD`: no aparece la
opción "I/O board SD" y el MEGA65 arranca siempre de la imagen.

## Créditos

- Core MEGA65: Paul Gardner-Stephen y el equipo del MEGA65.
- SID: rampa069 (verilog-mos-sid).
- Port anterior a Altera que abrió el camino: benitoss (Mega65_Altera).
- Framework de MiSTer: Sorgelig y los colaboradores de MiSTer.
- Port: Shaeon (Carlos Palmero).

Este port se ha hecho con la ayuda de Claude (Anthropic).
