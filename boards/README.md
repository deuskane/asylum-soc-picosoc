# Boards of PicoSoC

PicoSoC runs on the NanoXplore NG-MEDIUM kit DK625V0.

## Table of Contents

1. [Build and load](#build-and-load)
2. [Targets](#targets)
3. [Configuration of the board targets](#configuration-of-the-board-targets)
4. [Switches, buttons and LEDs](#switches-buttons-and-leds)
5. [UART pads](#uart-pads)
6. [SPI, I2C and PWM](#spi-i2c-and-pwm)
7. [Modbus scripts](#modbus-scripts)
8. [Digilent Basys1](#digilent-basys1)

## Build and load

`make <target>` compiles the programs, builds the bitstream with NXmap and loads it on the board:

```bash
make emu_ng_medium_soc1_wardrv_fsm_user_loop
tools/uart/uart.sh /dev/ttyUSB0 9600             # switches S5 S6 = 0 0; quit with Ctrl-A k y
```

It needs NXmap, FuseSoC, the C toolchain of the CPU, and an edalize with the back end `nxmap`. The
image `asylum-env` has neither NXmap nor this back end, so the CI does not run these targets.

## Targets

The name of a target is `emu_ng_medium_<configuration>_<cpu>[_fault][_<option>]`. The
[configurations](../README.md#configuration) `soc1` to `soc4` exist for both CPUs.

| Target | Program |
|--------|---------|
| `emu_ng_medium_soc<k>_openblaze8[_fault]` | [user.c](../esw/demo/user.c): banner, UART echo and one line per loop. `soc1` also reads an SPI flash |
| `emu_ng_medium_soc<k>_wardrv_fsm[_fault]`, `k` = 2 to 4 | [user_loop.c](../esw/demo/user_loop.c): one line per loop with a pseudo random number |
| `emu_ng_medium_soc1_wardrv_fsm_user_loop` | The same on `soc1` |
| `emu_ng_medium_soc1_wardrv_fsm` | `user.c` with an SPI flash, and the debug unit of the user CPU. It is the default target of `make` |
| `emu_ng_medium_soc3_wardrv_fsm_fault_debug` | `user_loop.c`, with the HWLA on its UART, the injection and status TAP, and the debug units of both CPUs |
| `emu_ng_medium_soc3_wardrv_fsm_fault_debug_hwla_jtag` | The same, with the HWLA captures read through JTAG |
| `emu_ng_medium_soc4_<cpu>_fault_spi` | `user.c`, with an SPI byte looped back inside the SPI master |
| `emu_ng_medium_soc<k>_<cpu>[_fault]_modbus_rtu` | [user_modbus_rtu.c](../esw/protocol/user_modbus_rtu.c): [Modbus RTU server](#modbus-scripts) |

Only the three targets with a debug unit have a JTAG chain. `make help` gives the complete list.

## Configuration of the board targets

These generics differ from the defaults of `PicoSoC_top`:

| Generic | Value |
|---------|-------|
| `FSYS` | `25_000_000` |
| `FSYS_INT` | `12_500_000`. `6_250_000` for the Modbus targets |
| `USER_NB_SWITCH` | `4` |
| `USER_BAUD_RATE`, `HWLA_BAUD_RATE`, `JTAG_BAUD_RATE` | `9600` |
| `HWLA_DEPTH`, `HWLA_PRE_TRIGGER` | `1024`, `16` |
| `USER_UART_DEPTH_TX`, `USER_UART_DEPTH_RX` | `4` |
| `USER_SPI_DEPTH_CMD`, `USER_SPI_DEPTH_TX`, `USER_SPI_DEPTH_RX` | `4` |
| `USER_SPI_NB_IO` | `2` |
| `DEBUG_ENABLE` | `false`, `true` for the two `_debug` targets |

To get the HWLA and the injection and status TAP in another target, set `DEBUG_ENABLE=true` in
[PicoSoC.core](../PicoSoC.core).

## Switches, buttons and LEDs

The pads are in [NanoXplore-DK625V0/pads.py](NanoXplore-DK625V0/pads.py). The buttons are active low.

| Board | Signal | Function |
|-------|--------|----------|
| S4, S3, S2, S1 | `switch_i[0]` to `switch_i[3]` | User switches |
| S5, S6 | `debug_mux_sel_i[1]`, `debug_mux_sel_i[0]` | [Function of the UART pads](#uart-pads) |
| S8, S9, S10 | `inject_error_i[0]` to `inject_error_i[2]` | Error in the copy 0, 1, 2 of the CPU |
| S11 | `arst_i` | Reset of the board |
| S12 | `it_user_i` | User interrupt |
| LED1 to LED8 | `led0_o[0]` to `led0_o[7]` | LED bank 0 |
| USER_D0 to USER_D2 | `led_diff_o[0]` to `led_diff_o[2]` | Errors counted by the supervisor |
| USER_D3 to USER_D7, USER_CS_N, USER_WE_N, USER_DATA_OE | `led1_o[0]` to `led1_o[7]` | LED bank 1 |

A push on a button lasts thousands of cycles of the SoC: S8 to S10 inject errors, and S12 repeats the
interrupt, until the release. One push can count many times on the LEDs.

## UART pads

Connect a 3.3 V FTDI cable to the test point TP2. The wiring does not change with the function:

| TP2 pin | Pad | FT232R cable | FTDI MPSSE cable |
|---------|-----|--------------|------------------|
| 1 | Ground | GND | GND |
| 2 | `uart_rx_i` | TXD | AD0 |
| 3 | `uart_tx_io` | RXD | AD1 |
| 4 | `uart_cts_b_io` | RTS# | AD2 |
| 5 | `uart_rts_b_io` | CTS# | AD3 |
| 7 | `debug_uart_tx_o` | RXD of a second cable, optional | |

S5 and S6 choose the function:

| S5 S6 | Function | Host tool |
|-------|----------|-----------|
| `0 0` | User UART, 9600 baud | [tools/uart/uart.sh](../tools/uart/uart.sh), or the [Modbus scripts](#modbus-scripts) |
| `0 1` | Captures of the logic analyzer, 9600 baud | [tools/hwla/hwla_capture.sh](../tools/hwla/hwla_capture.sh), see [Logic analyzer](../doc/debug.md#logic-analyzer) |
| `1 0` | JTAG pins | [OpenOCD and GDB](../doc/debug.md#openocd-and-gdb), adapter `ft232r` or `ft232h` |
| `1 1` | JTAG over the UART, 9600 baud | [OpenOCD and GDB](../doc/debug.md#openocd-and-gdb), adapter `remote_bitbang` |

> [!WARNING]
> Close the host tool before you change S5 or S6. In a wrong mode, the FPGA and the cable drive the
> same wire.

- The pads are in the bank 0, supplied at 3.3 V. The test point TP5 is at 2.5 V: do not connect a
  3.3 V cable to it.
- CTS# has a pull-up: without the wire RTS# of the cable, the user UART does not send.
- To use the cable without `sudo`, run [tools/udev/install.sh](../tools/udev/install.sh) once.

## SPI, I2C and PWM

| Signal | Pad |
|--------|-----|
| `spi_sclk_io`, `spi_cs_b_io` | USER_D9, USER_D8 |
| `spi_io_io[0]` (MOSI), `spi_io_io[1]` (MISO) | USER_D11, USER_D10 |
| `i2c_scl_io`, `i2c_sda_io` | TP1 pins 2 and 3, with weak pull-ups. Add pull-ups on the bus |
| `pwm_o` | TP1 pin 4 |

## Modbus scripts

Load a `_modbus_rtu` target of WardRV, set S5 S6 to `0 0`, then run the script. On OpenBlaze8, the
program stops answering after about 40 frames ([why](../doc/firmware.md#limits-of-the-compilers)).

```bash
python3 tools/modbus/modbus_server.py            # needs hjson and pymodbus 2.x
python3 tools/modbus/modbus_server_debug.py      # needs hjson and pyserial, prints every frame
```

`modbus_server.py` reads `switch`, writes the value to `led0` and a counter to `led1`, until Ctrl-C.
`modbus_server_debug.py` writes 1 to `led0`, then stops. The board is the slave `0x5A`, at 9600 baud. The serial port `/dev/ttyUSB0` is set in the scripts.

> [!IMPORTANT]
> The scripts use the base address of each GPIO, which is its register `isr`: the LEDs do not change.
> To drive them, add 2 (register `data`) to these addresses in the script.

## Digilent Basys1

[Digilent-Basys1/pads.ucf](Digilent-Basys1/pads.ucf) is a pin file only: no target uses it. It has no
pin for the UART, SPI, I2C, PWM, `it_user_i`, `inject_error_i` and `debug_mux_sel_i`.
