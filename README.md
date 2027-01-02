<!-- README model: https://github.com/deuskane/asylum-project/blob/main/doc/readme-model.md -->
[![Version](https://img.shields.io/github/v/tag/deuskane/asylum-soc-picosoc?filter=asylum-soc-PicoSoC-*&label=version&color=blue)](https://github.com/deuskane/asylum-soc-picosoc/tags)
[![License](https://img.shields.io/github/license/deuskane/asylum-soc-picosoc)](LICENSE)

[![CI](https://github.com/deuskane/asylum-soc-picosoc/actions/workflows/ci.yml/badge.svg)](https://github.com/deuskane/asylum-soc-picosoc/actions/workflows/ci.yml)
[![lint](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Fdeuskane%2Fasylum-soc-picosoc%2Fbadges%2Flint.json)](https://github.com/deuskane/asylum-soc-picosoc/actions/workflows/ci.yml)
[![sim](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Fdeuskane%2Fasylum-soc-picosoc%2Fbadges%2Fsim.json)](https://github.com/deuskane/asylum-soc-picosoc/actions/workflows/ci.yml)
[![syn](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Fdeuskane%2Fasylum-soc-picosoc%2Fbadges%2Fsyn.json)](https://github.com/deuskane/asylum-soc-picosoc/actions/workflows/ci.yml)

# PicoSoC

**A small SoC in VHDL around an 8-bit OpenBlaze8 or a 32-bit WardRV CPU, programmed in C: the usual peripherals, several CPUs, lock-step or TMR safety, and debug with OpenOCD and GDB.**

Part of the [Asylum project](https://github.com/deuskane/asylum-project), a collection of small IP cores, written to be read and learned from.

## Table of Contents

1. [Overview](#overview)
2. [Features](#features)
3. [Block Diagram](#block-diagram)
4. [Getting Started](#getting-started)
5. [Hardware Interfaces](#hardware-interfaces)
6. [Configuration](#configuration)
7. [Resources](#resources)
8. [Theory of Operation](#theory-of-operation)
9. [Memory Map](#memory-map)
10. [Programmer's Guide](#programmers-guide)
11. [Design Verification](#design-verification)
12. [Dependencies and Related IPs](#dependencies-and-related-ips)
13. [License](#license)

More pages: [firmware](doc/firmware.md), [debug](doc/debug.md), [boards](boards/README.md), [simulation](sim/README.md).

## Overview

PicoSoC connects the Asylum IPs around a CPU and runs C programs on them. The user SoC holds one or several CPU clusters and the peripherals. An optional supervisor SoC has its own CPU: it watches the redundant user CPUs and resets the user SoC after an error. The programs are compiled into the ROMs when a target is built. The same SoC runs in simulation and on a NanoXplore NG-MEDIUM board.

## Features

- CPU chosen at build time: `OpenBlaze8` (8-bit) or `WardRV_fsm` (32-bit RISC-V, RV32I), with the same peripherals and C drivers
- One or several CPU clusters, each with its ROM, interrupt controller and local RAM
- Peripherals: switches, two LED banks, UART, SPI, I2C, PWM, timer, CRC16, spinlock, mailbox, shared RAM
- CPU safety: none, lock-step (two copies compared) or TMR (three copies, majority vote)
- Supervisor SoC: resets the user SoC after a CPU error and counts the errors on 3 LEDs
- Fault injection in a chosen CPU copy, from a push button or through JTAG
- Debug of both CPUs (WardRV) with OpenOCD and GDB, through the pads of the UART
- Logic analyzer on the bus of the user CPU, triggered by the fault injection

## Block Diagram

![Block diagram of PicoSoC](doc/picosoc-overview.png)

Top: the supervisor SoC. Bottom: the user SoC. The dashed box is a CPU cluster, repeated `USER_NB_CPU` times. The interconnect ICN2 and the peripherals are shared. In the supervisor SoC, `LED 0` and `LED 1` are the GPIOs `RST` and `LED` of the [memory map](#memory-map).

## Getting Started

Everything but the FPGA tool is in the image `ghcr.io/deuskane/asylum-env`: GHDL, FuseSoC and the C toolchains of both CPUs ([using an Asylum IP](https://github.com/deuskane/asylum-project/blob/main/doc/using-an-ip.md)). Get the sources, then open a shell in the image and add the library of the IPs:

```bash
git clone https://github.com/deuskane/asylum-soc-picosoc
cd asylum-soc-picosoc
docker run --rm -it -v "$PWD":/workspace -w /workspace ghcr.io/deuskane/asylum-env:latest bash
fusesoc library add https://github.com/deuskane/asylum-cores --global   # in the image
```

### Simulate

```bash
make help                               # the targets
make sim_soc1_wardrv_fsm_c_user_uart    # compile esw/demo/user.c, simulate it, check the LEDs and the UART
```

The log is in `log/` and the waveform is `dut.fst`, in the directory of the target in `build/`. [sim/wave/](sim/wave/) has two GTKWave setups.

### Build a firmware

A target fixes the program of the ROM. To try your own program, change the main loop of [esw/demo/user_identity.c](esw/demo/user_identity.c) (LED0 = switches), then run a target that uses it:

```bash
make sim_soc1_wardrv_fsm_c_identity STEP=setup   # compile only
make sim_soc1_wardrv_fsm_c_identity              # compile and simulate: LED0 must follow the switches
```

To keep the original program, [add your own program](doc/firmware.md#add-a-program) to [PicoSoC.core](PicoSoC.core): one generator and one target.

### Build and load a board

This step needs NXmap, and an edalize with the back end `nxmap`: edalize 0.6.8, the version of the image, does not have it. The NG-MEDIUM kit (DK625V0) must be connected: the target also loads the bitstream.

```bash
make emu_ng_medium_soc1_wardrv_fsm_user_loop     # esw/demo/user_loop.c
tools/uart/uart.sh /dev/ttyUSB0 9600             # switches S5 S6 = 0 0; quit with Ctrl-A k y
```

LED0 follows the switches S1 to S4, and the terminal shows one line `Loop <number> <pseudo random number>` per iteration. Wiring, switches and the other targets: [boards/README.md](boards/README.md). Debug with GDB: [doc/debug.md](doc/debug.md#openocd-and-gdb).

### Use PicoSoC in a design

Add `asylum:soc:PicoSoC` to the `depend` list of your core (FuseSoC setup: [using an Asylum IP](https://github.com/deuskane/asylum-project/blob/main/doc/using-an-ip.md)), generate the entities `ROM_user` and `ROM_supervisor` [as the targets do](doc/firmware.md#add-a-program), then instantiate `PicoSoC_top`:

```vhdl
library asylum;
use     asylum.PicoSoC_pkg.all;

  ins_soc : PicoSoC_top
    generic map
    ( FSYS                  => 25_000_000
     ,FSYS_INT              => 12_500_000
     ,CPU_MODEL             => "WardRV_fsm"
     ,USER_BAUD_RATE        => 9600
     ,USER_SAFETY           => "tmr"            -- ROM_supervisor compiled with -DSAFETY_TMR
    )
    port map
    ( clk_i                 => clk
     ,arst_i                => arst_b
     ,switch_i              => switch           -- (7 downto 0)
     ,led0_o                => led0
     ,led1_o                => led1
     ,led_diff_o            => led_diff
     ,it_user_i             => button_b
     ,debug_mux_sel_i       => "00"             -- UART pads: 00 UART, 01 HWLA, 10 JTAG, 11 JTAG over the UART
     ,uart_rx_i             => uart_rx
     ,uart_tx_io            => uart_tx
     ,uart_cts_b_io         => uart_cts_b
     ,uart_rts_b_io         => uart_rts_b
     ,spi_sclk_io           => spi_sclk
     ,spi_cs_b_io           => spi_cs_b
     ,spi_io_io             => spi_io           -- (7 downto 0)
     ,i2c_scl_io            => i2c_scl          -- pull-up on the board
     ,i2c_sda_io            => i2c_sda
     ,pwm_o                 => pwm
     ,inject_error_i        => inject_error_b
     ,debug_uart_tx_o       => debug_uart_tx
    );
```

## Hardware Interfaces

Top-level entity: **`PicoSoC_top`** ([hdl/PicoSoC_top.vhd](hdl/PicoSoC_top.vhd)), component in `asylum.PicoSoC_pkg`. The switches, the buttons, the reset, the inputs of the UART and `debug_mux_sel_i` are synchronized inside.

| Group | Name | Direction | Type | Description |
|-------|------|-----------|------|-------------|
| Clock, reset | `clk_i` | in | std_logic | Board clock, frequency `FSYS` |
| | `arst_i` | in | std_logic | Asynchronous reset, active level `RESET_POLARITY` |
| Switches, LEDs | `switch_i` | in | std_logic_vector(USER_NB_SWITCH-1 downto 0) | Switches, read by the user SoC |
| | `led0_o` | out | std_logic_vector(USER_NB_LED0-1 downto 0) | LED bank 0 of the user SoC |
| | `led1_o` | out | std_logic_vector(USER_NB_LED1-1 downto 0) | LED bank 1 of the user SoC |
| | `led_diff_o` | out | std_logic_vector(2 downto 0) | LEDs of the supervisor (count of the errors, modulo 8). Without supervisor: the difference flags of the CPU copies |
| UART pads | `uart_rx_i` | in | std_logic | UART receive, or JTAG TCK |
| | `uart_tx_io` | inout | std_logic | UART transmit (output), or JTAG TDI (input) |
| | `uart_cts_b_io` | inout | std_logic | UART Clear To Send, active low (input), or JTAG TDO (output during the scans, else `'Z'`) |
| | `uart_rts_b_io` | inout | std_logic | UART Request To Send, active low (output), or JTAG TMS (input) |
| SPI | `spi_sclk_io` | inout | std_logic | SPI clock |
| | `spi_cs_b_io` | inout | std_logic | Chip select, active low |
| | `spi_io_io` | inout | std_logic_vector(USER_SPI_NB_IO-1 downto 0) | Data lanes. In single mode: 0 MOSI, 1 MISO, 2 WP#, 3 HOLD# |
| I2C | `i2c_scl_io` | inout | std_logic | I2C clock, open drain: pull-up on the board |
| | `i2c_sda_io` | inout | std_logic | I2C data, open drain: pull-up on the board |
| PWM | `pwm_o` | out | std_logic | PWM output, low while the PWM is disabled |
| Fault injection | `inject_error_i` | in | std_logic_vector(2 downto 0) | Bit `i` injects an error in the copy `i` of the CPU, active level `USER_FAULT_POLARITY` |
| Interrupt | `it_user_i` | in | std_logic | User interrupt (push button), active level `USER_IT_POLARITY` |
| Debug | `debug_mux_sel_i` | in | std_logic_vector(1 downto 0) | Function of the UART pads: `00` user UART, `01` UART of the HWLA, `10` JTAG, `11` JTAG over the UART |
| | `debug_uart_tx_o` | out | std_logic | Captures of the HWLA, UART 8N1. `'1'` without HWLA or with `HWLA_LINK = "jtag"` |

## Configuration

| Name | Type | Default | Description |
|------|------|---------|-------------|
| `FSYS` | positive | `50_000_000` | Frequency of `clk_i` in Hz |
| `FSYS_INT` | positive | `50_000_000` | Frequency of the SoC in Hz: `clk_i` is divided by `FSYS/FSYS_INT`, a whole number |
| `RESET_POLARITY` | string | `"low"` | Active level of `arst_i`: `"low"` or `"high"` |
| `CPU_MODEL` | string | `"OpenBlaze8"` | `"OpenBlaze8"` or `"WardRV_fsm"`, for the user and supervisor CPUs. The ROMs must be compiled for this CPU |
| `USER_NB_CPU` | natural | `1` | Number of CPU clusters of the user SoC |
| `USER_ICN_TARGET_SEL` | string | `"or"` | How the user interconnects select a response: `"or"` or `"mux"` |
| `USER_ICN_MASTER_SEL` | string | `"fix"` | Arbitration between the clusters: `"fix"` or `"roundrobin"` |
| `USER_RAM1_DEPTH` | natural | `128` | Bytes of the local RAM of a cluster, a power of 2 up to 128 |
| `USER_RAM2_DEPTH` | natural | `64` | Bytes of the shared RAM, a power of 2 up to 64 |
| `USER_NB_SWITCH` | positive | `8` | Width of `switch_i`, 1 to 8 |
| `USER_NB_LED0`, `USER_NB_LED1` | positive | `8` | Width of `led0_o` and `led1_o`, 1 to 8 |
| `USER_BAUD_RATE` | integer | `115200` | Baud rate of the user UART after the reset |
| `USER_UART_DEPTH_TX`, `USER_UART_DEPTH_RX` | positive | `1` | Depth of the UART FIFOs, a power of 2 |
| `USER_SPI_DEPTH_CMD`, `USER_SPI_DEPTH_TX`, `USER_SPI_DEPTH_RX` | positive | `1` | Depth of the SPI FIFOs, a power of 2 |
| `USER_SPI_NB_IO` | natural | `8` | Number of SPI data pads, up to 8 |
| `USER_MAILBOX_FIFO0_DEPTH_TX`, `USER_MAILBOX_FIFO0_DEPTH_RX`, `USER_MAILBOX_FIFO1_DEPTH_TX`, `USER_MAILBOX_FIFO1_DEPTH_RX` | natural | `4` | Depth of the mailbox FIFOs, 0 or a power of 2. A channel holds the bytes of both FIFOs |
| `USER_SAFETY` | string | `"lock-step"` | CPU safety: `"none"`, `"lock-step"` or `"tmr"` |
| `USER_LOCK_STEP_DEPTH` | natural | `2` | Lock-step: delay of the second copy, in cycles |
| `USER_FAULT_INJECTION` | boolean | `True` | Connects the fault injection to the CPUs |
| `USER_FAULT_POLARITY` | string | `"low"` | Active level of `inject_error_i` |
| `USER_IT_POLARITY` | string | `"low"` | Active level of `it_user_i` |
| `SUPERVISOR` | boolean | `True` | Adds the supervisor SoC |
| `SUPERVISOR_ICN_TARGET_SEL` | string | `"or"` | As `USER_ICN_TARGET_SEL`, for the supervisor |
| `SUPERVISOR_ICN_MASTER_SEL` | string | `"fix"` | As `USER_ICN_MASTER_SEL`, for the supervisor |
| `SUPERVISOR_RAM_DEPTH` | natural | `128` | Bytes of the supervisor RAM, a power of 2 up to 128 |
| `DEBUG_ENABLE` | boolean | `True` | Adds the logic analyzer (HWLA) and the JTAG TAP of fault injection and status |
| `USER_CPU_DEBUG_ENABLE` | boolean | `False` | Adds a RISC-V debug unit to the user CPU of every cluster (`WardRV_fsm` only) |
| `SUPERVISOR_CPU_DEBUG_ENABLE` | boolean | `False` | Adds a RISC-V debug unit to the supervisor CPU (`WardRV_fsm` and `SUPERVISOR` only) |
| `JTAG_BAUD_RATE` | integer | `115200` | Baud rate of JTAG over the UART |
| `HWLA_LINK` | string | `"uart"` | Output of the HWLA captures: `"uart"` or `"jtag"` |
| `HWLA_BAUD_RATE` | integer | `115200` | Baud rate of the HWLA captures with `HWLA_LINK = "uart"` |
| `HWLA_DEPTH` | positive | `64` | Samples of a capture, a power of 2 |
| `HWLA_PRE_TRIGGER` | natural | `32` | Samples before the trigger, 0 to `HWLA_DEPTH - 1` |
| `HWLA_TIMESTAMP_WIDTH` | natural | `16` | Width of the timestamp of a sample, in SoC cycles. 0: no timestamp |

The names of the targets give the configuration:

| Name | Supervisor | `USER_SAFETY` |
|------|------------|---------------|
| `soc1` | no | `"none"` |
| `soc2` | no | `"lock-step"` |
| `soc3` | yes | `"lock-step"` |
| `soc4` | yes | `"tmr"` |
| `soc5` | no | `"tmr"` |

`soc3x2` is `soc3` with 2 CPU clusters. `_fault` is a target with fault injection.

## Resources

**SkyWater sky130, version 4.10.2**

| Rule | Description | Objective | Area (µm²) | kGE | Fmax (MHz) |
|---|---|---|---|---|---|
| `syn_soc1` | `PicoSoC_top`, `SUPERVISOR = false`, `USER_SAFETY = "none"`, `USER_FAULT_INJECTION = false`, `DEBUG_ENABLE = false` | speed<br>area | 205436<br>193578 | 54.73<br>51.57 | 224.0<br>147.1 |
| `syn_soc4_ng_medium` | `PicoSoC_top`, `USER_SAFETY = "tmr"`, `DEBUG_ENABLE = false`, NG-MEDIUM generics | speed<br>area | 513754<br>499431 | 136.87<br>133.05 | 195.4<br>120.7 |
| `syn_wardrv_soc1` | `PicoSoC_top`, `CPU_MODEL = "WardRV_fsm"`, `SUPERVISOR = false`, `USER_SAFETY = "none"`, `USER_FAULT_INJECTION = false`, `DEBUG_ENABLE = false` | speed<br>area | 175243<br>171193 | 46.69<br>45.61 | 171.8<br>116.7 |
| `syn_wardrv_soc4_ng_medium` | `PicoSoC_top`, `CPU_MODEL = "WardRV_fsm"`, `USER_SAFETY = "tmr"`, `DEBUG_ENABLE = false`, NG-MEDIUM generics | speed<br>area | 415606<br>403462 | 110.72<br>107.49 | 163.2<br>115.6 |
| `_syn_wardrv_soc4_ng_medium_debug` | `PicoSoC_top`, `CPU_MODEL = "WardRV_fsm"`, `USER_SAFETY = "tmr"`, `USER_CPU_DEBUG_ENABLE = true`, `SUPERVISOR_CPU_DEBUG_ENABLE = true`, NG-MEDIUM generics | speed<br>area | 4377435<br>4071628 | 1166.20<br>1084.73 | 157.6<br>133.1 |

**Lattice ECP5, version 4.10.2**

| Rule | Description | Objective | LUT4 | FF | CCU2C | LUTRAM | MUX | BRAM | DSP | Fmax (MHz) |
|---|---|---|---|---|---|---|---|---|---|---|
| `syn_soc1` | `PicoSoC_top`, `SUPERVISOR = false`, `USER_SAFETY = "none"`, `USER_FAULT_INJECTION = false`, `DEBUG_ENABLE = false` | speed<br>area | 2661<br>2273 | 869<br>869 | 97<br>97 | 74<br>74 | 472<br>174 | 1<br>1 | 0<br>0 | 54.9<br>46.9 |
| `syn_soc4_ng_medium` | `PicoSoC_top`, `USER_SAFETY = "tmr"`, `DEBUG_ENABLE = false`, NG-MEDIUM generics | speed<br>area | 4163<br>3470 | 1042<br>1042 | 190<br>190 | 186<br>186 | 960<br>262 | 2<br>2 | 0<br>0 | 52.5<br>39.5 |
| `syn_wardrv_soc1` | `PicoSoC_top`, `CPU_MODEL = "WardRV_fsm"`, `SUPERVISOR = false`, `USER_SAFETY = "none"`, `USER_FAULT_INJECTION = false`, `DEBUG_ENABLE = false` | speed<br>area | 4268<br>3599 | 1185<br>1185 | 83<br>83 | 64<br>64 | 904<br>284 | 2<br>2 | 0<br>0 | 76.6<br>66.6 |
| `syn_wardrv_soc4_ng_medium` | `PicoSoC_top`, `CPU_MODEL = "WardRV_fsm"`, `USER_SAFETY = "tmr"`, `DEBUG_ENABLE = false`, NG-MEDIUM generics | speed<br>area | 10362<br>8765 | 2315<br>2315 | 134<br>134 | 178<br>178 | 2356<br>846 | 4<br>4 | 0<br>0 | 65.4<br>49.3 |
| `_syn_wardrv_soc4_ng_medium_debug` | `PicoSoC_top`, `CPU_MODEL = "WardRV_fsm"`, `USER_SAFETY = "tmr"`, `USER_CPU_DEBUG_ENABLE = true`, `SUPERVISOR_CPU_DEBUG_ENABLE = true`, NG-MEDIUM generics | speed<br>area | 20776<br>16751 | 5012<br>5012 | 372<br>372 | 186<br>186 | 5448<br>1373 | 9<br>9 | 0<br>0 | 57.1<br>44.6 |

[How the figures are measured](https://github.com/deuskane/asylum-project/blob/main/doc/resources.md). `_syn_wardrv_soc4_ng_medium_debug` is too long for every push: run it from [Manual target](https://github.com/deuskane/asylum-soc-picosoc/actions/workflows/manual.yml). NG-MEDIUM generics: the ones of the [board targets](boards/README.md#configuration-of-the-board-targets). In sky130 the ROMs, the RAMs and the capture memory of the HWLA (1024 samples in the last row) become flip-flops and logic: they are most of the area. In the last row, the capture memory is 1012 kGE (speed) and 935 kGE (area), and the rest of the SoC is 154 kGE and 149 kGE.

## Theory of Operation

| File | Unit | Role |
|------|------|------|
| [hdl/PicoSoC_top.vhd](hdl/PicoSoC_top.vhd) | `PicoSoC_top` | Top level: connects the units below, input polarities, JTAG chain |
| [hdl/PicoSoC_clkrst.vhd](hdl/PicoSoC_clkrst.vhd) | `PicoSoC_clkrst` | Clock divider and resets |
| [hdl/PicoSoC_pads.vhd](hdl/PicoSoC_pads.vhd) | `PicoSoC_pads` | Pads: SPI, I2C, and the UART pads shared with the HWLA and JTAG |
| [hdl/PicoSoC_user.vhd](hdl/PicoSoC_user.vhd) | `PicoSoC_user` | User SoC: CPU clusters, interconnects and peripherals |
| [hdl/PicoSoC_supervisor.vhd](hdl/PicoSoC_supervisor.vhd) | `PicoSoC_supervisor` | Supervisor SoC: CPU, ROM, GIC, RAM and two GPIOs |
| [hdl/cpu_safety.vhd](hdl/cpu_safety.vhd) | `cpu_safety` | 1, 2 or 3 copies of a user CPU, compare and vote |
| [hdl/cpu_wrapper.vhd](hdl/cpu_wrapper.vhd) | `cpu_wrapper` | One CPU, chosen by `CPU_MODEL`, and its debug unit |
| [hdl/PicoSoC_inject.vhd](hdl/PicoSoC_inject.vhd) | `PicoSoC_inject` | Fault injection: keeps a request until the error is detected |
| [hdl/PicoSoC_tap.vhd](hdl/PicoSoC_tap.vhd) | `PicoSoC_tap` | JTAG TAP of fault injection and status |
| [hdl/PicoSoC_hwla.vhd](hdl/PicoSoC_hwla.vhd) | `PicoSoC_hwla` | Logic analyzer and its link, a UART or a JTAG TAP |
| [hdl/PicoSoC_jtag_over_uart.vhd](hdl/PicoSoC_jtag_over_uart.vhd) | `PicoSoC_jtag_over_uart` | JTAG driven by the bytes of a UART |
| [hdl/PicoSoC_pkg.vhd](hdl/PicoSoC_pkg.vhd) | `PicoSoC_pkg` | Address maps, interrupt sources, JTAG IDCODEs, components |
| (generated) | `ROM_user`, `ROM_supervisor` | Programs of [esw/](esw/), compiled when the target is built |

### Clock, reset and boot

The SoC runs on one clock, `clk_i` divided by `FSYS/FSYS_INT`. `arst_i` is synchronized on this clock. It resets the supervisor SoC and the debug units.

With a supervisor, its firmware releases the reset of the user SoC through a GPIO. Without supervisor, the user SoC starts after `arst_i`. Every CPU starts at address 0 of its ROM.

### Clusters and interconnects

Each cluster has a CPU, a ROM and an interconnect ICN1 with its GIC and its RAM1. ICN1 sends every other address to ICN2, shared by the clusters. A CPU fetches its instructions from its own ROM, not from the bus.

All the clusters run the same program. A WardRV CPU reads its cluster number in the CSR `mhartid`. The spinlock, the mailbox and RAM2 are the means to share data: [esw/demo/user_hello.c](esw/demo/user_hello.c) is an example. Neither the spinlock nor the `"fix"` arbitration is fair: wait a random time after a release.

### CPU safety

`cpu_safety` holds the copies of the CPU of one cluster. A difference between two copies sets a difference flag, until the reset of the user SoC. The flags of all the clusters are ORed.

![Lock-step](doc/picosoc-cpu_safety-lock_step.png)

Lock-step: the copy 0 drives the SoC. The copy 1 gets the same inputs `USER_LOCK_STEP_DEPTH` cycles later, and its outputs are compared with the delayed outputs of the copy 0. A difference sets the flag 0.

![TMR](doc/picosoc-cpu_safety-TMR.png)

TMR: the 3 copies get the same inputs, and a majority vote of their outputs drives the SoC. The flags 0, 1, 2 show a difference between the copies 0 and 1, 1 and 2, 2 and 0.

### Fault injection

A request flips one bit of the instructions read by a copy of the CPU. It comes from `inject_error_i` or from the JTAG register INJECT. `PicoSoC_inject` keeps the request, even of one cycle, until a difference flag of this copy rises.

- A request that stays active injects again after each detection.
- Without safety, nothing detects the error: it lasts until INJECT returns to 0, or until `arst_i`.
- The bits of INJECT inside the copies reach the port `inject_i` of `cpu_wrapper`. The two CPUs of PicoSoC do not use them: they are free for a hardened CPU.

### Supervisor

The three difference flags are the interrupt sources of the supervisor. Its firmware, [esw/system/supervisor.c](esw/system/supervisor.c), reacts to an error:

- Lock-step: it resets the user SoC and adds 1 to `led_diff_o`.
- TMR (compiled with `-DSAFETY_TMR`): the vote hides a first error, so it only masks the flags that rose. At the next error, it resets the user SoC, unmasks the flags and adds 1 to `led_diff_o`.

### Debug

The 4 pads of the user UART have 4 functions, chosen by `debug_mux_sel_i`. One 3.3 V FTDI cable is then the terminal, the receiver of the logic analyzer captures, and the JTAG probe. The JTAG functions need at least one TAP: `DEBUG_ENABLE`, or the debug unit of a CPU. In the function `11`, any USB-UART cable is a JTAG probe.

Pads, JTAG chain, logic analyzer, OpenOCD and GDB on the board: [doc/debug.md](doc/debug.md).

![JTAG Chain](doc/picosoc-jtag.png)

## Memory Map

The bus has 8-bit addresses and 8-bit data. The names are the ones of the C headers [addrmap_user.h](esw/include/addrmap_user.h) and [addrmap_supervisor.h](esw/include/addrmap_supervisor.h). The base addresses are set in [hdl/PicoSoC_pkg.vhd](hdl/PicoSoC_pkg.vhd).

User SoC:

| Address | Name | Unit | Registers |
|---------|------|------|-----------|
| `0x00`-`0x01` | `GIC` | Interrupt controller, one per cluster | [GIC](https://github.com/deuskane/asylum-system-gic#registers) |
| `0x02`-`0x03` | `SPINLOCK` | Spinlock, 2 locks | [Spinlock](https://github.com/deuskane/asylum-system-spinlock#registers) |
| `0x04`-`0x07` | `SWITCH` | GPIO of `switch_i`, interrupt on both edges | [GPIO](https://github.com/deuskane/asylum-component-gpio#registers) |
| `0x08`-`0x0B` | `LED0` | GPIO of `led0_o` | [GPIO](https://github.com/deuskane/asylum-component-gpio#registers) |
| `0x0C`-`0x0F` | `LED1` | GPIO of `led1_o` | [GPIO](https://github.com/deuskane/asylum-component-gpio#registers) |
| `0x10`-`0x13` | `CRC` | CRC16, polynomial `0xA001`, LSB first (Modbus) | [CRC](https://github.com/deuskane/asylum-component-crc#registers) |
| `0x14`-`0x17` | `MAILBOX` | Mailbox, 2 channels | [Mailbox](https://github.com/deuskane/asylum-system-mailbox#registers) |
| `0x18`-`0x1F` | `SPI` | SPI master, CS# 0 only | [SPI](https://github.com/deuskane/asylum-communication-spi#registers) |
| `0x20`-`0x27` | `UART` | UART | [UART](https://github.com/deuskane/asylum-communication-uart#registers) |
| `0x28`-`0x2F` | `TIMER` | Timer, 32 bits | [Timer](https://github.com/deuskane/asylum-component-timer#registers) |
| `0x34`-`0x37` | `PWM` | PWM | [PWM](https://github.com/deuskane/asylum-component-pwm#registers) |
| `0x38`-`0x3F` | `I2C` | I2C master and slave, SCL at 100 kHz after the reset | [I2C](https://github.com/deuskane/asylum-communication-i2c#registers) |
| `0x40`-`0x7F` | `RAM_GLO` | RAM2, shared, `USER_RAM2_DEPTH` bytes | |
| `0x80`-`0xFF` | `RAM_LOC` | RAM1, one per cluster, `USER_RAM1_DEPTH` bytes | |

`0x30`-`0x33` is not used: a write is ignored, a read returns 0.

Interrupt sources of the user GIC, the same for every cluster:

| Bit | C mask | Source |
|-----|--------|--------|
| 0 | `GIC_IT_USER_MSK` | `it_user_i` |
| 1 | `GIC_UART_MSK` | UART |
| 2 | `GIC_TIMER_MSK` | Timer |
| 3 | `GIC_MAILBOX0_MSK` | Mailbox channel 0 not empty |
| 4 | `GIC_MAILBOX1_MSK` | Mailbox channel 1 not empty |
| 5 | `GIC_SWITCH_MSK` | Edge on a switch |
| 6 | `GIC_SPI_MSK` | SPI |
| 7 | `GIC_I2C_MSK` | I2C |

Supervisor SoC:

| Address | Name | Unit | Registers |
|---------|------|------|-----------|
| `0x10`-`0x13` | `RST` | GPIO bit 0: reset of the user SoC, active low | [GPIO](https://github.com/deuskane/asylum-component-gpio#registers) |
| `0x20`-`0x23` | `LED` | GPIO of `led_diff_o` | [GPIO](https://github.com/deuskane/asylum-component-gpio#registers) |
| `0x40`-`0x41` | `GIC` | Interrupt controller, sources 0 to 2: the difference flags | [GIC](https://github.com/deuskane/asylum-system-gic#registers) |
| `0x80`-`0xFF` | `RAM` | RAM, `SUPERVISOR_RAM_DEPTH` bytes | |

## Programmer's Guide

The programs are in [esw/](esw/), and the C drivers in [esw/include/](esw/include/). The list of the programs, how to add one, the drivers and the limits of the compilers: [doc/firmware.md](doc/firmware.md).

1. Include `addrmap_user.h`: it gives the base addresses, the interrupt masks and every driver.
2. Set the direction of the GPIOs: `gpio_setup(SWITCH, INPUT)`, `gpio_setup(LED0, OUTPUT)`.
3. Set up the UART: `uart_setup(UART, CLOCK_FREQ, BAUD_RATE, 0)`. Both values come from the options of the generator. Without the option `-DHAVE_UART`, the UART functions do nothing. The driver turns on the flow control: the UART sends only while `uart_cts_b_io` is 0.
4. Set up the interrupts: clear the old events with `gic_clr`, enable the sources with `gic_it_enable`, then call `interrupt_setup(isr)` and `interrupt_enable()`. The UART, the timer, `SWITCH`, the SPI and the I2C have their own mask too: enable the event there with the same macros, for example `gic_it_enable(TIMER, TIMER_IT_DONE_MSK)`.
5. In the interrupt routine, read `gic_isr`, serve the source, then clear it with `gic_clr`, in the peripheral first, then in the GIC. The received data of the UART, the SPI, the I2C and the mailbox keep the source active: read them before the clear. For `SWITCH`, the timer and the events of the SPI and the I2C, clear the event in the peripheral before you serve it: a new event during the service is then not lost.

> [!IMPORTANT]
> Clear a GIC source before you enable it: the GIC also records the events of the masked sources.

> [!WARNING]
> `CLOCK_FREQ` must be equal to `FSYS_INT`. Otherwise the UART runs at a wrong baud rate.

> [!WARNING]
> A read of an empty FIFO or a write to a full one (UART, SPI, I2C, mailbox) stops the CPU, without interrupt, until the FIFO has data or room. It also stops the other clusters: nothing can then fill or empty the mailbox. Read its status before each access.

### Example

LED0 shows the switches, and LED1 counts the interrupts of `it_user_i`. The interrupt repeats as long as the input is active:

```c
#include <stdint.h>
#include "addrmap_user.h"

ISR_FCT                                  // interrupt routine: void isr(void)
{
  if (gic_isr(GIC) & GIC_IT_USER_MSK)
    {
      gpio_wr(LED1, gpio_rd(LED1)+1);
      gic_clr(GIC, GIC_IT_USER_MSK);     // write 1 to clear
    }
}

void main()
{
  gpio_setup(SWITCH, INPUT);
  gpio_setup(LED0  , OUTPUT);
  gpio_setup(LED1  , OUTPUT);
  gpio_wr   (LED1  , 0);

  gic_clr      (GIC, GIC_IT_USER_MSK);   // old events
  gic_it_enable(GIC, GIC_IT_USER_MSK);
  interrupt_setup(isr);
  interrupt_enable();

  while (1)
    gpio_wr(LED0, gpio_rd(SWITCH));
}
```

## Design Verification

Every testbench checks its results by itself. Those of `PicoSoC_top` run the programs of [esw/](esw/), and each scenario starts from the reset.

| Testbench | DUT | What it tests |
|-----------|-----|---------------|
| [tb_PicoSoC](sim/picosoc/tb_PicoSoC.vhd) | `PicoSoC_top` | LEDs, switches, interrupts and UART lines of the demonstration programs, several clusters, fault injection in lock-step and TMR, HWLA captures, pad functions, JTAG chain, CPU debug units, and one program per peripheral |
| [tb_PicoSoC_modbus_rtu](sim/modbus_rtu/tb_PicoSoC_modbus_rtu.vhd) | `PicoSoC_top` | Modbus RTU server [user_modbus_rtu.c](esw/protocol/user_modbus_rtu.c), with and without faults |
| [tb_PicoSoC_tap](sim/tap/tb_PicoSoC_tap.vhd) | `PicoSoC_tap` | Injection register of the JTAG TAP, bit by bit |
| [tb_PicoSoC_openocd](sim/openocd/tb_PicoSoC_openocd.vhd) | `PicoSoC_top` | Co-simulation with the real OpenOCD and GDB, using the files of the board |

Together, the targets cover both CPUs and the configurations `soc1` to `soc5`. Tables of the scenarios, co-simulation and mutation tests: [sim/README.md](sim/README.md).

Not simulated: `USER_ICN_TARGET_SEL = "mux"`, `USER_ICN_MASTER_SEL = "roundrobin"`, the depths of the RAMs, of the lock-step, of the mailbox and of the SPI FIFOs other than their defaults, less than 8 switches, LEDs or SPI data pads, and the board targets. How to run the targets or a list of scenarios, and the CI: [verification flow](https://github.com/deuskane/asylum-project/blob/main/doc/verification.md).

## Dependencies and Related IPs

| Core | Repository | Purpose |
|------|------------|---------|
| `asylum:processor:OpenBlaze8` (>= 2.1.0) | [asylum-processor-OpenBlaze8](https://github.com/deuskane/asylum-processor-OpenBlaze8) | 8-bit CPU |
| `asylum:processor:WardRV` (>= 1.8.16) | [asylum-processor-WardRV](https://github.com/deuskane/asylum-processor-WardRV) | 32-bit CPU and its debug unit, GDB helpers of the co-simulation |
| `asylum:infrastructure:icn` (>= 1.0.0) | [asylum-infrastructure_icn](https://github.com/deuskane/asylum-infrastructure_icn) | Interconnects |
| `asylum:system:GIC` (>= 2.0.0) | [asylum-system-gic](https://github.com/deuskane/asylum-system-gic) | Interrupt controllers |
| `asylum:system:spinlock` (>= 1.0.0) | [asylum-system-spinlock](https://github.com/deuskane/asylum-system-spinlock) | Spinlock |
| `asylum:system:mailbox` (>= 1.1.0) | [asylum-system-mailbox](https://github.com/deuskane/asylum-system-mailbox) | Mailbox |
| `asylum:component:GPIO` (>= 1.0.0) | [asylum-component-gpio](https://github.com/deuskane/asylum-component-gpio) | Switches, LEDs, supervisor GPIOs |
| `asylum:component:timer` (>= 2.0.0) | [asylum-component-timer](https://github.com/deuskane/asylum-component-timer) | Timer |
| `asylum:component:crc` (>= 1.0.0) | [asylum-component-crc](https://github.com/deuskane/asylum-component-crc) | CRC16 |
| `asylum:component:PWM` (>= 1.0.0) | [asylum-component-pwm](https://github.com/deuskane/asylum-component-pwm) | PWM |
| `asylum:component:ram` (>= 1.2.0) | [asylum-component-ram](https://github.com/deuskane/asylum-component-ram) | RAMs |
| `asylum:component:fifo` (>= 1.0.0) | [asylum-component-fifo](https://github.com/deuskane/asylum-component-fifo) | FIFOs of the peripherals |
| `asylum:component:clock_divider` (>= 1.0.0) | [asylum-component-clock_divider](https://github.com/deuskane/asylum-component-clock_divider) | Clock of the SoC |
| `asylum:communication:uart` (>= 4.0.0) | [asylum-communication-uart](https://github.com/deuskane/asylum-communication-uart) | User UART, UART of the HWLA, JTAG over the UART |
| `asylum:communication:SPI` (>= 4.0.0) | [asylum-communication-spi](https://github.com/deuskane/asylum-communication-spi) | SPI master |
| `asylum:communication:I2C` (>= 3.0.0) | [asylum-communication-i2c](https://github.com/deuskane/asylum-communication-i2c) | I2C master and slave |
| `asylum:debug:jtag` (>= 1.4.0) | [asylum-debug-jtag](https://github.com/deuskane/asylum-debug-jtag) | TAPs, pad multiplexer, JTAG over the UART |
| `asylum:debug:HWLA` (>= 3.1.0) | [asylum-debug-hwla](https://github.com/deuskane/asylum-debug-hwla) | Logic analyzer, and `hwla2vcd.py` to read its captures |
| `asylum:target:techmap` (>= 1.0.0) | [asylum-target-techmap](https://github.com/deuskane/asylum-target-techmap) | Synchronizers and pad buffers |
| `asylum:utils:pkg` (>= 1.13.0) | [asylum-utils-pkg](https://github.com/deuskane/asylum-utils-pkg) | `sbi_pkg`, `logic_pkg`, `math_pkg`, `string_pkg` |
| `asylum:utils:generators` (>= 1.0.0) | [asylum-utils-generators](https://github.com/deuskane/asylum-utils-generators) | `pbcc_gen` and `rvcc_gen` compile the programs into ROMs; `ghdl_synth` and `yosys_synth` for the lint and syn targets |
| `bitvis:verification:uvvm` | [UVVM](https://github.com/UVVM/UVVM) | Verification library, UART and I2C models |
| `asylum:verification:uvvm` (>= 1.3.0), `asylum:verification:openocd` (>= 1.0.0) | [asylum-verification-uvvm](https://github.com/deuskane/asylum-verification-uvvm) | JTAG BFMs, OpenOCD co-simulation |
| `fmf:memory:flash_nor` | [Free Model Foundry](https://www.freemodelfoundry.com) | SPI flash models of the testbench |

All the IPs: [asylum-project](https://github.com/deuskane/asylum-project).

## License

Apache License 2.0, see [LICENSE](LICENSE).

The SPI flash models (`fmf:memory:flash_nor`, GPL-2.0) are used by the simulation targets only. They are not in this repository and not part of the SoC.
