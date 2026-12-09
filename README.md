# MEGA65 for MiSTer

Port of the [MEGA65](https://mega65.org) core to the MiSTer FPGA (DE10-Nano).

**Status: work in progress.** It boots the OpenROMs and the MEGA65 ROM
(BASIC 65) from an SD card image, with keyboard, joysticks, mouse, serial port, attic RAM, the
MiSTer clock and D81 disks mounted from the MiSTer menu. Spanish version:
[README_ES.md](README_ES.md).

## Using the core

### Files

Put in `/media/fat/games/MEGA65/`:

- An SD card image (`.vhd`) with the files of the `sdcard-files` folder of a
  MEGA65 release (`MEGA65.ROM` if you have it, `BANNER.M65`, `FREEZER.M65`,
  `*.D81`...). See *SD card image* below.
- Optionally, D81 disk images to mount as drive 8.

Name the image `boot.vhd` to have it mounted when the core starts. Without an
image the core starts with the free OpenROMs. The ROM (`MEGA65.ROM`) is
loaded from the image by the hypervisor, as on the real machine; it is not
included because it is copyrighted.

The `sdcard-files` must match the core version: each MEGA65 release (0.96,
0.97, 0.98...) has its own, and older ones don't work well with this core.
This core follows **release 0.97**: take them from the
[MEGA65 R6 core 0.97](https://files.mega65.org?id=5fddec06-abc1-46a8-8990-342c8d84e11f)
on the MEGA65 Filehost (a `.7z` archive: extract it first). The
[latest core](https://files.mega65.org/?id=CoreMEGA65R6norom) link always
points to the newest release, which may be newer than this core supports.

The ROM is copyrighted and is not included. With a MEGA65, copy its
`MEGA65.ROM`. Without one, the MEGA65 team publishes on the Filehost diff
files (`.BDF`) that turn the original Commodore 65 ROM (`911001.bin`, which
can be found online) into a MEGA65 ROM with `bspatch`
(`bspatch 911001.bin MEGA65.ROM 920xxx.BDF`); use the one for the ROM version
of the release.

### Menu

| Option | What it does |
|---|---|
| Mount SD card | The SD card image (internal card of the MEGA65) |
| Drive 8 (D81) | A D81 in the floppy drive (unit 8). While it is mounted it replaces whatever image the MEGA65 had in drive 0, like a disk in the real drive; unmounting it leaves the drive empty. Read-only files are write-protected disks. It needs the SD card image to be mounted too. |
| Aspect ratio, Swap Joysticks | The joystick fire button can be remapped in the MiSTer's *Define joystick buttons* (default: A) |
| Joystick buttons | *Fire* (default A) is the joystick fire button. *Fire 2* and *Fire 3* (defaults B and X) are the second and third buttons of two- and three-button C64 joysticks, read on POT X and POT Y (a pressed button reads low); they work on a control port without the mouse |
| Mouse (1351) | The USB mouse as a Commodore 1351 mouse in control port 1 (the default) or 2, or *Off*. Left button is fire and right button is joystick up, as on a 1351; in BASIC 65, `MOUSE ON` shows a pointer that follows it |
| CRT scanlines | *MEGA65* leaves the VIC-IV CRT emulation ($D054.5) as the MEGA65 sets it (on, unless changed); *Off* removes the scanlines whatever $D054.5 says. This is the way to turn them off whatever the MEGA65 configuration says |
| I/O board SD | *On* connects the SD slot of the MiSTer I/O board to the MEGA65 as its external microSD (see [I/O board SD card](#io-board-sd-card)). Off by default; it takes effect at the next reset |
| Keyboard, PC layout | *Positional* (the default) puts each PC key on the MEGA65 key in the same place. *Symbolic* types what is printed on the PC key, for the *PC layout* chosen (US, UK, German or Spanish): see [Keyboard](#keyboard) |
| Reset | Same as the reset button |
| Reset to utility menu | Resets with ALT held for 3 s, which on the real machine is ALT + power on: the utility menu (configuration, SD card formatter, etc.). Holding ALT (or both SHIFTs) during a normal reset also works. On the MEGA65 the hypervisor disables the utility menu once BASIC has started until the next power cycle; here it stays available, as a reset is the closest MiSTer has to a power cycle. The menu offers *Configure MEGA65*, *SDCARD FDISK+FORMAT UTILITY* and *Keyboard test*, packed with exomizer in the colour RAM as on the MEGA65. FDISK asks which card to use: the internal one (bus 0) is the mounted VHD image and the external one (bus 1) is the I/O board card, if the *I/O board SD* option is on; it erases everything on the selected card after typing DELETE EVERYTHING. The ROM, BASIC 65 (80x50 text) and many programs overwrite that area, so the hypervisor keeps a copy in attic RAM ($8FF0800, taken on the first boot after the core is loaded) and puts it back when the utility menu is entered |

### Keyboard

| MEGA65 | PC keyboard |
|---|---|
| RUN/STOP | Esc |
| RESTORE | Page Up (hold it ~1 s to open the Freezer) |
| C= / MEGA | Windows key |
| ALT | Alt |
| NO SCROLL | End (MiSTer takes Scroll Lock) |
| HELP | Pause |
| CLR/HOME | Home |
| £ | Insert |
| ↑ | Delete |
| F9 - F14 | F9, F11, F10 (F12 opens the OSD) |
| ESC | Page Down (MiSTer takes Print Screen for screenshots) |

With *Keyboard: Positional* keys go by position, not by what is printed on
them (the C64/MEGA65 symbols sit where they are on a US keyboard). F2, F4, F6
and F8 are SHIFT + F1, F3, F5 and F7, as on the MEGA65.

With *Keyboard: Symbolic* the symbol keys type what is printed on them for the
*PC layout* in the OSD (US, UK, German or Spanish): on a US keyboard SHIFT+2
gives @ and SHIFT+' gives ", and ^, _ and backslash give ↑, ← and £. The core
releases or presses SHIFT around those keys as the MEGA65 needs, holding the
next key 20 ms so the MEGA65 sees SHIFT change first. On the German and
Spanish layouts AltGr picks the symbols it shows on the keycaps (@, [, ], \)
and does not act as ALT. Symbols the MEGA65 does not have (umlauts, ñ, ç,
{, }, |, ~) type nothing. Letters, digits, function keys and the keys in the
table above work as in Positional. Games that read the keyboard matrix
directly are best played with *Positional*.

Keypad: 7, 9, 1 and 3 are joystick 1 up, left, down and right, 0 is its fire
and 5 is joystick 2 fire. **Num Lock** is also HELP and switches the cursor
keys between cursor keys and joystick 2: if the cursor keys stop working,
press Num Lock again.

### Networking

With `MEGA65_NET` (see below), the MEGA65's Ethernet controller ($D6E0-$D6EF) works through
[MiSTer NetBridge](https://github.com/shaeon/MiSTer_NetBridge) (by James
Gill): a helper on the MiSTer's Linux side passes the frames between a small
area of DDR3 and the DE10-Nano's network port, so the MEGA65 is a machine of
its own on your network. Install the helper and turn it on as its README
explains (Scripts menu: *netbridge*); with no helper running the core works
as usual without network. The MAC address is the one MEGA65 software sets.

The virtual PHY keeps two transmit frames and one received frame of 1536
bytes in logic (the FPGA's memory blocks are all in use). Networking is **off** in the
release builds: NetBridge is not part of the official MiSTer framework, so it
stays out until something like it is. To build the core with it (about 3,500
ALMs more), add `set_global_assignment -name VERILOG_MACRO "MEGA65_NET=1"` to
`MEGA65.qsf`. GitHub Actions also builds this version on every push
(`MEGA65_NET_YYYYMMDD.rbf`, in the *Actions* tab, not in the releases).

### Serial port

The C65 UART (`$D600`-`$D609`) is connected to the MiSTer's UART. Pick a
*UART mode* on the OSD's System page (for example *Modem* for telnet BBSes)
and its *Baud* (300 to 38400). The MEGA65 ROM has no RS-232 driver (`OPEN
2,2` gives DEVICE NOT PRESENT), so programs drive the registers directly:

| Register | |
|---|---|
| `$D600` | data: write to send, read to take the received byte |
| `$D601` | status: bit 0 byte received, 1 overrun, 3 framing error, 6 ready to send |
| `$D602` | control: 192 = send and receive on, 8 data bits, no parity |
| `$D603`/`$D604` | divisor, low/high byte |
| `$D609` | 0 = the divisor counts 81 MHz ticks (baud = 81000000 / (divisor + 1)), 1 (the default) = 443.4 kHz ticks |

For example 38400 baud is `POKE 54793,0` and divisor 2108 (`POKE 54787,60` and
`POKE 54788,8`); 9600 is 8437 (`POKE 54787,245` and `POKE 54788,32`). BASIC is
too slow to read every byte at 38400, so receive with a machine code loop.

### BASIC 65 disk commands

| | |
|---|---|
| `DIR` | Directory of the disk in drive 8 (`DIR U9` for drive 9) |
| `DLOAD "NAME"` | Load a program (`*` works as a wildcard: `DLOAD "ATT*"`) |
| `RUN` | Run the loaded program |
| `RUN "NAME"` | Load and run |
| `BOOT` | Boot the disk (runs `AUTOBOOT.C65`) |
| `MOUNT "DISK.D81"` | Mount a D81 that is inside the SD card image (newer ROMs) |
| `GO64` | C64 mode; then `LOAD "*",8,1` and `RUN` |
| `MONITOR` | Machine code monitor |

The Freezer (hold RESTORE) can also change the disk in drive 8 to any D81 in
the SD card image: press `0`, choose the image, and `F3` to go back. It
needs `FREEZER.M65` (and its helpers, from the `sdcard-files` of a MEGA65
release) and a system partition with freeze slots, where the frozen program
is saved. An SD card prepared by a real MEGA65 has both; for an image made
by `m65sd.py`, add the slots with `m65sd.py syspart IMAGE --slots 16` (see
below).

### SD card image

`tools/m65sd.py` (Python 3, no other dependencies) creates and edits the
images without having to mount them:

```
python3 tools/m65sd.py create MEGA65.vhd sdcard-files/ MEGA65.ROM   # new image, 512 MB
python3 tools/m65sd.py ls  MEGA65.vhd                             # list files
python3 tools/m65sd.py add MEGA65.vhd GAME.D81 DEMO.D81           # add / replace
python3 tools/m65sd.py rm  MEGA65.vhd DEMO.D81                    # delete
python3 tools/m65sd.py get MEGA65.vhd MEGA65.D81                  # copy a file out
python3 tools/m65sd.py footer card.img                            # make an image attachable in Windows
python3 tools/m65sd.py copy big.vhd MEGA65.vhd --size 2048        # same files in a new 2 GB image
python3 tools/m65sd.py syspart old.vhd                            # add the system partition to an older image
python3 tools/m65sd.py syspart MEGA65.vhd --slots 16              # add 16 freeze slots (1 MB each) for the Freezer
```

`syspart --slots` puts a new system partition with the freeze slots at the
end of the image (the file grows by about 1 MB per slot) and leaves the FAT32
partition and its files as they are.

New images have a minimal MEGA65 system partition (type $41 with the
`MEGA65SYS00` header only) between the configuration sector (sector 1) and
the FAT32 partition, as a card set up by the MEGA65 has: the original
hypervisor only applies the Configuration Utility settings (PAL/NTSC, CRT
emulation, audio...) when it finds one. `syspart` adds it to images made by
earlier versions (`anadir_particion_sistema.bat` on Windows), and `copy` keeps
the settings of the old image. The hypervisor of this core also applies them
without a system partition, and boots in PAL when there are none (the
original boots in NTSC until the configuration is read). It also no longer
switches to NTSC when the utility menu is entered (it did so the menu would
show on any monitor; the MiSTer scaler takes both).

To shrink an image (say an 8 GB card dump to 2 GB), `copy` makes a new one of
the given size with all the files of the old one; cutting the file does not
work, because the partition table and the FAT describe the full size and
files can be anywhere in it. The new size is the size of the data: the
512-byte VHD footer goes after it (2048 MB gives a 2,147,484,160-byte file).
Keep it at 4095 MB or less if the MiSTer SD card is FAT32 rather than exFAT.

Sources can be files, folders or `.zip` files (e.g. the release zip). Files
are stored contiguously, which the MEGA65 needs for D81 images, and names
are 8.3. On Windows, `tools/windows/` has `crear_sd.bat`, `anadir_a_sd.bat`,
`ver_sd.bat` and `reducir_sd.bat` (drag a big image onto it to get a 2 GB
`MEGA65.vhd`): drag the files onto them (they work on `MEGA65.vhd` next
to them). The images also carry a VHD footer, so Windows can attach them
(double click) to copy files by hand.

### I/O board SD card

With **I/O board SD** on, the SD slot of the MiSTer I/O board becomes the
MEGA65's external microSD (SD card bus 1), and the mounted image stays as the
internal SD card (bus 0). It works as on a real MEGA65 with a card in the
rear microSD slot: the hypervisor uses bus 1 whenever a card answers there
("USING SDCARD BUS 1" while booting), and the image otherwise. The MEGA65
talks to the card directly over SPI, at the same speed as on the real
machine, so its contents can be updated by taking it out and filling it on a
computer, like a real MEGA65 card.

- The card must be set up as a MEGA65 card: SDHC (4 GB or more), FAT32, with
  `MEGA65.ROM` and the release files, and a system partition with freeze
  slots for the Freezer. A card formatted by the MEGA65's FDISK has all of
  that; so does a card with an image made by `m65sd.py` (`create`, then
  `syspart --slots 16`) written to it sector by sector (Win32 Disk Imager,
  balenaEtcher, `dd`...).
- The option is off by default because the hypervisor boots from any card it
  finds on bus 1: with a card from another core in the slot, the MEGA65
  would not boot from its image.
- It takes effect at the next reset, when the hypervisor chooses the card.
- It needs the I/O board's SD slot; without it, the option does nothing.
- The MEGA65 writes to the card (settings, the Freezer, disk images), as on
  the real machine: keep a copy of anything valuable on it.

### Attic RAM test

`tools/attictest/ATTIC.D81` (mount it as drive 8) has `ATTICTEST`, which writes and reads back 256-byte blocks in each of the 8 MB of
attic RAM and prints the result:

```
DLOAD "ATTICTEST"
RUN
```

`tools/atticben/ATTICBEN.D81` has `ATTICBEN`, which measures the time per
access (ns, loop included) for sequential, every 8 bytes, every 64 bytes,
random over 4 MB and write accesses, in chip RAM (as a reference) and in attic
RAM, and shows which controller the core has (`DDR3R` or `SDRAM`):

```
DLOAD "ATTICBEN"
RUN
```

## How it is built

The MEGA65 sources are not copied: [MEGA65/mega65-core](https://github.com/MEGA65/mega65-core)
is a git submodule in `rtl/mega65-core`, so upstream changes can be pulled in
by updating the submodule and regenerating `files.qip`. The submodule is the
`mister` branch of the fork [shaeon/mega65-core](https://github.com/shaeon/mega65-core),
with a few small changes meant for upstream (new ports and generics keep
their defaults, so the MEGA65 boards build as before):

- Verilog modules instantiated as components (Quartus cannot instantiate
  Verilog from VHDL with `entity work.x`).
- Two small VIC-IV code changes that Quartus needs (same behaviour).
- Generics to leave out blocks that have no use on MiSTer and do not fit:
  UART monitor, matrix mode, buffered UART, touch panel and the real floppy
  drive logic. The on-screen keyboard stays (the utility menu's keyboard
  test uses it); its ROM (`rtl/port/oskmem.vhd`) is generated by
  `tools/build_roms.sh`.
- `sdcardio`: an external disk image for drive 0 (the D81 mounted from the
  MiSTer menu), used like a disk in the real floppy drive.
- `iomapper`/`c65uart`: an external real-time clock at `$FFD7110` (the
  MiSTer clock) and an override for the model ID in `$D629`.
- `slow_devices`: the expansion RAM read timeout as a generic (the DDR3 is
  slower to answer than HyperRAM); `gs4510`: the power-on value of the CPU
  attic RAM line cache (`$D7FE.2`) as a generic.

The CIA is the one of release 0.97.2 (`rtl/port/cia6526.vhd`): the one in
the development branch makes the MEGA65 ROM hang at start on this port.
Everything MiSTer-specific lives outside the submodule:

| Path | What |
|---|---|
| `MEGA65.sv` | MiSTer top: PLL, hps_io, SD card emulation, video, audio, attic RAM in DDR3 |
| `rtl/mega65_mister.vhd` | Board container (the equivalent of `mega65r6.vhdl`) |
| `rtl/port/` | Replacements for files that upstream generates with its Makefile or that are Xilinx-specific |
| `rtl/port/sid/`, `rtl/verilog-mos-sid/` | SIDs: [rampa069/verilog-mos-sid](https://github.com/rampa069/verilog-mos-sid) (submodule), four SIDs sharing one filter and one table of cutoff curves |
| `rtl/port/mif/` | Initial memory contents (hypervisor, character ROM, OpenROMs) |
| `tools/gen_files_qip.py` | Builds `files.qip` from the upstream R6 file list |
| `tools/build_roms.sh` | Rebuilds the MIF files from the submodule |
| `tools/m65sd.py`, `tools/windows/` | Create and edit SD card images |

## Building

```
git clone --recursive https://github.com/shaeon/MEGA65_MiSTer
python3 tools/gen_files_qip.py     # only after updating the submodule
tools/build_roms.sh                # only after updating the submodule
```

Then compile `MEGA65.qpf` with Quartus 17.0 (Lite) as any MiSTer core.
Synthesis needs about 6-7 GB of RAM and a full build takes about 45 minutes.
Ready-made cores are in `releases/`. GitHub Actions (`.github/workflows/build.yml`)
compiles the core on every push, with and without networking, and leaves the
RBFs in the *Actions* tab; a `v*` tag also creates a Release with the one
without networking.

## Chameleon96

The version for the Chameleon96 (512 MB of DDR3, Template_MiSTer_ch96 by
Manuel Teira) is [shaeon/MEGA65_MiSTer_ch96](https://github.com/shaeon/MEGA65_MiSTer_ch96).
It follows this repository and builds `MEGA65_AAAAMMDD_ch96.rbf`; there the
attic RAM is 64 MB at DDR3 address $10000000, in the 256 MB that the
Chameleon96 Linux keeps for the FPGA. The Chameleon96 has no secondary SD
slot, so its build defines `MEGA65_NO_IOSD`: no "I/O board SD" option, and
the MEGA65 always boots from the image.

## Attic RAM

The MEGA65 expansion ("attic") RAM at $8000000 normally lives in the DDR3
(`rtl/port/ddr3_attic.vhd`), so no SDRAM board is needed: 64 MB at DDR3
address $30000000 on the DE10-Nano, $10000000 on the Chameleon96.

The DDR3 controller runs at 81 MHz (the clock of `slow_devices`). A read that
misses fetches the whole 64-byte block around the address with one DDR3 burst
(8 words, about the cost of a single word) into a 1 KB direct-mapped block
cache, and answers as soon as the requested word arrives; if another miss
comes in while the rest of the block is arriving, its burst is requested
straight away. Writes go to the DDR3 and also update the cache. Sequential
reads (DMA, music data) are about three times faster than with one DDR3 read
per access. `MEGA65_DDR3_162=1` runs the controller at 162 MHz instead
(experimental: 10-20 % less per access in simulation; Quartus needs
`set_global_assignment -name SEED 2` to meet timing).

It can go in the MiSTer SDRAM board instead, with the MEGA65's own SDRAM
controller (`rtl/port/sdram_controller.vhd`), by adding to `MEGA65.qsf`:

```
set_global_assignment -name VERILOG_MACRO "MEGA65_ATTIC_SDRAM=1"
```

The SDRAM runs at 81 MHz, the clock of `slow_devices` (the MEGA65 boards use
162 MHz, but many MiSTer SDRAM boards are not reliable above 120-130 MHz);
`MEGA65_SDRAM_162=1` runs it at 162 MHz. Two fixes to the controller: a
request that arrived right after a refresh, or on the same clock as a cache
line prefetch, could be lost (and a lost read hangs the CPU).

With the SDRAM the attic RAM is 32 MB, which every MiSTer SDRAM board has
(32, 64 and 128 MB boards all work). The controller is set up as Benitoss did
for the Poseidon/NeptUNO (commit c1ada0b of Mega65_Altera): SDRAM
initialised at power-up (200 us at 162 MHz, 400 us at 81, eight refreshes), 9-bit columns, SDRAM clock
at 180 degrees and the CPU attic cache off ($D7FE.2) with $D7FE.4 = 1. Unlike
his version, the refresh interval stays at 7.8 us (8K refreshes every 64 ms,
what both the W9825G6KH and the AS4C16M16SA ask for), and A9 is driven low in
column commands so 64 and 128 MB boards do not see a stray column bit.

`MEGA65_SDRAM_READ_WAIT` (0, 1 or 2) adds wait states between the read command
and the first data word. 0 is Benitoss's value; the MiSTer board has longer
traces, so if the attic test fails try 1 and then 2 (2 is what the MEGA65
boards use).

## Resources

| | Used |
|---|---|
| ALM | 34,478 / 41,910 (82 %) |
| M10K | 553 / 553 (100 %) |
| DSP | 106 / 112 (95 %) |

## Credits

- MEGA65 core: Paul Gardner-Stephen and the MEGA65 team.
- SID: rampa069 (verilog-mos-sid).
- Previous Altera port that showed the way: benitoss (Mega65_Altera).
- MiSTer framework: Sorgelig and the MiSTer contributors.
- Port: Shaeon (Carlos Palmero).

This port was developed with the help of Claude (Anthropic).
