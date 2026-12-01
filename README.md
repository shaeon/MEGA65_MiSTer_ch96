# MEGA65 for MiSTer

Port of the [MEGA65](https://mega65.org) core to the MiSTer FPGA (DE10-Nano).

**Status: work in progress.** It boots the OpenROMs and the MEGA65 ROM
(BASIC 65) from an SD card image, with keyboard, joysticks, attic RAM, the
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

The MEGA65 core releases (with their `sdcard-files` folder) and the ROM are
on the [MEGA65 Filehost](https://files.mega65.org). Release archives are
`.7z`: extract them first.

### Menu

| Option | What it does |
|---|---|
| Mount SD card | The SD card image (internal card of the MEGA65) |
| Drive 8 (D81) | A D81 in the floppy drive (unit 8). While it is mounted it replaces whatever image the MEGA65 had in drive 0, like a disk in the real drive; unmounting it leaves the drive empty. Read-only files are write-protected disks. It needs the SD card image to be mounted too. |
| Aspect ratio, Swap Joysticks | |
| CRT scanlines | *MEGA65 setting* leaves the VIC-IV CRT emulation ($D054.5) as the MEGA65 sets it (on, unless changed); *Off* removes the scanlines whatever $D054.5 says. The MEGA65 only applies the setting saved in the Configuration Utility when the SD card has a MEGA65 system partition, which the images made with `m65sd.py` do not have, so this is the way to turn them off for good |
| Reset | Same as the reset button |
| Reset to utility menu | Resets with ALT held for 3 s, which on the real machine is ALT + power on: the utility menu (configuration, SD card formatter, etc.). Holding ALT (or both SHIFTs) during a normal reset also works. On the MEGA65 the hypervisor disables the utility menu once BASIC has started until the next power cycle; here it stays available, as a reset is the closest MiSTer has to a power cycle. The menu offers *Configure MEGA65* and *Keyboard test* (kept in the colour RAM as on the MEGA65; the SD card formatter is left out, use `tools/m65sd.py`). The ROM, BASIC 65 (80x50 text) and many programs overwrite that area, so the hypervisor keeps a copy in attic RAM ($8FF0800, taken on the first boot after the core is loaded) and puts it back when the utility menu is entered |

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

Keys go by position, not by what is printed on them (the C64/MEGA65
symbols sit where they are on a US keyboard). F2, F4, F6 and F8 are SHIFT +
F1, F3, F5 and F7, as on the MEGA65.

Keypad: 7, 9, 1 and 3 are joystick 1 up, left, down and right, 0 is its fire
and 5 is joystick 2 fire. **Num Lock** is also HELP and switches the cursor
keys between cursor keys and joystick 2: if the cursor keys stop working,
press Num Lock again.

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
needs `FREEZER.M65` and the MEGA65 system partition (an SD card prepared by
a real MEGA65 has both; images made by `m65sd.py` do not have the system
partition).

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
```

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
compiles the core on every push and leaves the RBF in the *Actions* tab; a
`v*` tag also creates a Release with it.

## Chameleon96

The version for the Chameleon96 (512 MB of DDR3, Template_MiSTer_ch96 by
Manuel Teira) is [shaeon/MEGA65_MiSTer_ch96](https://github.com/shaeon/MEGA65_MiSTer_ch96).
It follows this repository and builds `MEGA65_AAAAMMDD_ch96.rbf`; there the
attic RAM is 64 MB at DDR3 address $10000000, in the 256 MB that the
Chameleon96 Linux keeps for the FPGA.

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
