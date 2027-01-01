# Debug of PicoSoC

PicoSoC is debugged through the 4 pads of its UART. One 3.3 V USB cable is, in turn, the terminal of
the program, the receiver of the logic analyzer and the JTAG probe of OpenOCD and GDB.

![UART pads and JTAG chain](picosoc-jtag.png)

## Table of Contents

1. [UART pads](#uart-pads)
2. [JTAG chain](#jtag-chain)
3. [Injection and status TAP](#injection-and-status-tap)
4. [CPU debug units](#cpu-debug-units)
5. [JTAG timing](#jtag-timing)
6. [JTAG over the UART](#jtag-over-the-uart)
7. [OpenOCD and GDB](#openocd-and-gdb)
8. [OpenOCD commands](#openocd-commands)
9. [Logic analyzer](#logic-analyzer)

## UART pads

`debug_mux_sel_i` gives the pads to one function (`jtag_pad_mux` of
[asylum-debug-jtag](https://github.com/deuskane/asylum-debug-jtag)):

| Pad | FT232R cable | FTDI MPSSE cable | `00`: user UART | `01`: UART of the HWLA | `10`: JTAG | `11`: JTAG over the UART |
|-----|--------------|------------------|-----------------|------------------------|------------|--------------------------|
| `uart_rx_i` | TXD | AD0 | RX, input | not used | TCK, input | RX, input |
| `uart_tx_io` | RXD | AD1 | TX, output | TX, output | TDI, input | TX, output |
| `uart_cts_b_io` | RTS# | AD2 | CTS#, input | not used | TDO, output during a scan | not used |
| `uart_rts_b_io` | CTS# | AD3 | RTS#, output | not used | TMS, input | not used |

- The wiring is the same in every mode. The FTDI MPSSE cables are the FT232H, and the channel A of
  the FT2232H.
- The user UART keeps running when it does not own the pads: its CTS# is seen active, so the program
  never waits.
- In mode `01`, TX stays at `'1'` without `DEBUG_ENABLE`, or with `HWLA_LINK = "jtag"`.

> [!WARNING]
> Stop the terminal or OpenOCD, change `debug_mux_sel_i`, then start the next tool. In a wrong mode,
> two outputs drive the same wire: series resistors of about 330 ohms limit the current.

## JTAG chain

The TAPs share TCK and TMS. TDI goes through them in this order, then to TDO:

| Order | TAP | Present with | IDCODE |
|-------|-----|--------------|--------|
| 1 | Debug unit of the user CPU, one TAP per cluster `i`, from the cluster 0 | `USER_CPU_DEBUG_ENABLE` | `0x10001001` + `i` x `0x10000` |
| 2 | Debug unit of the supervisor CPU | `SUPERVISOR_CPU_DEBUG_ENABLE` | `0x10002001` |
| 3 | Captures of the HWLA | `DEBUG_ENABLE` and `HWLA_LINK = "jtag"` | `0x10004001` |
| 4 | Injection and status | `DEBUG_ENABLE` | `0x10003001` |

- An absent TAP is a wire. OpenBlaze8 has no debug unit.
- Every TAP has an instruction register of 5 bits. There is no TRST pin: 5 cycles of TCK with TMS = 1
  reset the TAPs, and `arst_i` too.
- Without any TAP, nothing drives TDO: OpenOCD finds only ones.
- The TAP of the captures is `jtag_axis` of
  [asylum-debug-jtag](https://github.com/deuskane/asylum-debug-jtag): instructions CONFIG `00010` and
  TX `00011`.

## Injection and status TAP

| Instruction | Register | Bits |
|-------------|----------|------|
| `00001` | IDCODE | 32 bits |
| `00010` | INJECT, written | [2:0] error in the copy 0, 1, 2 of the CPU, as `inject_error_i`. [3] not used. [7:4], [11:8], [15:12] requests inside the copy 0, 1, 2 (`inject_i` of `cpu_wrapper`) |
| `00010` | INJECT, read | [2:0] difference flags of the user SoC: copies 0 and 1, 1 and 2, 2 and 0. [15:3] 0 |
| `00011` | STATUS, read | See below |

- INJECT keeps its value until the next write. A request in [2:0] is held until its detection, and a
  write of 0 clears it: [Fault injection](../README.md#fault-injection).
- The requests inside the copies are levels: they last until the bit returns to 0. The CPUs of
  PicoSoC ignore them. A hardened CPU connects them to its own injection.
- `USER_FAULT_INJECTION = false` removes the effect of INJECT.

Fields of STATUS, from the bit 0:

| Field | Bits | Meaning |
|-------|------|---------|
| `led0`, `led1` | `USER_NB_LED0`, `USER_NB_LED1` | `led0_o`, `led1_o` |
| `led_diff` | 3 | `led_diff_o` |
| `switch` | `USER_NB_SWITCH` | `switch_i` |
| `user_running` | 1 | The user SoC is out of reset |
| `supervisor_running` | 1 | The supervisor SoC is out of reset |
| `hwla_arm` | 1 | Always 1: the HWLA is armed again after each capture |
| `hwla_armed` | 1 | The capture runs, no trigger yet |
| `hwla_triggered` | 1 | Trigger seen, the capture is not completely sent |
| `hwla_sending` | 1 | A byte of the capture waits for the link |

The fields are read without synchronizer: a bit that changes during the read has its old or its new
value.

## CPU debug units

The debug unit is `WardRV_debug` of
[asylum-processor-WardRV](https://github.com/deuskane/asylum-processor-WardRV) (RISC-V Debug
Specification 1.0). It is in `cpu_wrapper`, next to the CPU.

- In lock-step and TMR, each copy has its debug unit, and their JTAG outputs are compared or voted.
  The copies halt and resume together: no difference flag.
- `ndmreset` of the user CPU resets the user SoC. `ndmreset` of the supervisor CPU resets the
  supervisor SoC, which holds the user SoC in reset.
- Only `arst_i` resets the debug units: a reset of the user SoC by the supervisor keeps the session.
- The debugger has no direct access to the bus. The CPU does the memory accesses, so it must be
  halted.

Halt and resume of the user CPU, from a simulation. After `haltreq`, the CPU stops reading its ROM
and LED0 does not follow the switches any more. `resumereq` starts the program again:

![Halt and resume of the user CPU through the JTAG pads](PicoSoC-jtag-halt-resume.svg)

## JTAG timing

One synchronizer in `PicoSoC_top` samples TCK on the clock of the SoC, for the whole chain and for
both JTAG modes. A bounce of TCK shorter than a clock period gives one edge, and all the TAPs see the
same edges. The price is a limit on TCK:

| Parameter | Value |
|-----------|-------|
| Frequency of TCK | Less than about `FSYS_INT / 8`: 1.5 MHz for a SoC at 12.5 MHz |
| TCK high, TCK low | More than 3 cycles of the SoC each |
| TMS and TDI hold after the rising edge of TCK | About 3 cycles of the SoC |
| TDO valid after the falling edge of TCK | About 3 cycles of the SoC |

TCK is not a clock of the design: no clock to declare for the FPGA tool. The path from the pad to the
synchronizer is a false path.

## JTAG over the UART

In mode `11`, OpenOCD sends the changes of the JTAG pins as bytes on the serial port
(`remote_bitbang`), and `jtag_bitbang` drives the chain. The bytes and their speed:
[JTAG over a UART](https://github.com/deuskane/asylum-debug-jtag/blob/main/doc/jtag-over-uart.md).

- The UART has 8 data bits, no parity, 1 stop bit, at `JTAG_BAUD_RATE`.
- The reset requests of OpenOCD (SRST, TRST) and its LED are ignored. Use the reset of the debug unit.
- The link stays up during a reset of the user SoC.
- A bit read costs 3 bytes. TCK is about 320 Hz at 9600 baud, and 3.8 kHz at 115200 baud.

The same halt and resume through the UART, at 921600 baud, then the first bytes of a scan:

![Halt and resume of the user CPU through JTAG over the UART](PicoSoC-jtag-uart-halt-resume.svg)

![remote_bitbang bytes of a DR scan](PicoSoC-jtag-uart-bytes.svg)

## OpenOCD and GDB

You need, on the host:

- OpenOCD 0.11 or later, with its RISC-V target;
- a RISC-V GDB: `gdb-multiarch` or `riscv-none-elf-gdb`;
- `socat`, for JTAG over the UART only;
- access to the cable without `sudo`: run [tools/udev/install.sh](../tools/udev/install.sh) once, then
  log out and in. `--uninstall` removes the rules.

The adapter depends on the cable and on the mode of the pads:

| Adapter | Cable | `debug_mux_sel_i` | Speed |
|---------|-------|-------------------|-------|
| [ft232r](../tools/openocd/ft232r.cfg) | USB-UART cable with an FT232R | `10` | 1 MHz asked, on a SoC at 12.5 MHz |
| [ft232h](../tools/openocd/ft232h.cfg) | FTDI MPSSE cable with an FT232H | `10` | 500 kHz |
| [remote_bitbang](../tools/openocd/remote_bitbang.cfg) | Any USB-UART cable | `11` | `JTAG_BAUD_RATE` |

For an FT2232H, change `vid_pid` to `0x0403 0x6010` in `ft232h.cfg`, and run `openocd` directly
([below](#give-the-chain)): `openocd.sh` looks for an FT232H.

Debug the user CPU on the NG-MEDIUM board ([wiring](../boards/README.md#uart-pads)):

1. Load a target with a debug unit, for example:

   ```bash
   make emu_ng_medium_soc1_wardrv_fsm
   ```

2. Close the terminal, set the switches S5 S6 to `1 0`, and start OpenOCD:

   ```bash
   tools/openocd/openocd.sh ft232r
   ```

   Or, with any other cable, set S5 S6 to `1 1` and use two terminals:

   ```bash
   tools/openocd/remote_bitbang_setup.sh /dev/ttyUSB0 9600    # Ctrl-C to stop
   tools/openocd/openocd.sh remote_bitbang
   ```

3. Start GDB:

   ```bash
   gdb-multiarch -ex "set architecture riscv:rv32" \
                 -ex "mem 0x80000040 0x80000100 rw" \
                 -ex "target extended-remote localhost:3333"
   ```

4. Quit GDB and OpenOCD, then set S5 S6 back to `0 0`.

`openocd.sh` checks the version of OpenOCD, the cable and the TCP ports. Then it finds the chain,
prints it and opens one GDB port per CPU, from 3333, in the order of the chain from TDO:

```
PicoSoC JTAG chain : 1 TAP(s), from TDO
TAP 0 : IDCODE 0x10001001 : user.cpu0
Info : starting gdb server for user.cpu0 on 3333
```

> [!IMPORTANT]
> The `mem` command keeps GDB inside the RAM. Without it, GDB reads code addresses on the data bus,
> where the ROM is not: these reads reach the peripherals, take a spinlock or empty a FIFO.

What works in GDB:

- Halt (Ctrl-C), `continue`, registers, RAM.
- One instruction with `monitor stepi`, not with `stepi`.
- No breakpoint: the program is in a ROM, and the CPUs are built without hardware breakpoint
  (`NB_TRIGGERS = 0`). `break`, `hbreak`, `step` and `next` do not work.
- To follow the program, compare the program counter with the `.lst` file of the
  [firmware](firmware.md#add-a-program).

After a reset of the board, the TAPs have lost their state: restart OpenOCD, or run
`jtag arp_init` in its console.

### Give the chain

By default, `picosoc.cfg` accepts the chain that it finds. To check the IDCODEs of the bitstream,
print the chain, then give it:

```bash
tools/openocd/openocd.sh ft232r discover      # prints: set picosoc_chain {user cpu0 0x10001001}
openocd -f tools/openocd/ft232r.cfg -c "set picosoc_chain {user cpu0 0x10001001}" -f tools/openocd/picosoc.cfg
```

The list goes from TDO to TDI: chip, TAP and IDCODE of each TAP. The names of PicoSoC are
`user cpu<i>`, `supervisor cpu`, `picosoc hwla` and `picosoc inject`. A TAP with another IDCODE stays
in the chain, without GDB port.

## OpenOCD commands

Use them in the console of OpenOCD (`telnet localhost 4444`), or in GDB after `monitor`.

| Command | Action |
|---------|--------|
| `picosoc_help` | List of the commands for the CPUs |
| `status` | State and program counter of every CPU |
| `select <cpu>` | CPU of the next commands: `user`, `user1`, `sup`, or its index in `status` |
| `stop`, `run`, `stop_all`, `run_all`, `stepi` | Halt, resume, one instruction |
| `halt_cause`, `pc`, `set_pc`, `regs`, `read_reg`, `write_reg` | State and registers of a halted CPU |
| `read_byte`, `write_byte`, `read_mem`, `write_mem` | Peripherals (8 bits) and memory (32 bits). A running CPU is halted during the access |
| `bp_add`, `bp_del` | Hardware breakpoints. They fail in PicoSoC, whose CPUs have none |
| `picosoc_inject <value>` | Writes INJECT and returns the difference flags read before the write |
| `picosoc_inject_cpu <copy> <mask>` | Requests inside one copy of the CPU, until a mask of 0 |
| `picosoc_status [nb_switch [nb_led0 [nb_led1]]]` | Fields of STATUS. The default widths, 4, 8 and 8, are the ones of the NG-MEDIUM targets |
| `picosoc_hwla_status` | Flags of the HWLA. Same arguments |
| `picosoc_hwla_dump <file> [captures [bytes [timeout]]]` | Reads captures through JTAG, see [Logic analyzer](#logic-analyzer) |

Inject an error in the copy 0, then end the injection:

```
> picosoc_inject 0x1
> picosoc_inject 0x0
```

The `picosoc_*` commands but `picosoc_help` need the injection and status TAP (`DEBUG_ENABLE`).

## Logic analyzer

With `DEBUG_ENABLE`, an instance of [HWLA](https://github.com/deuskane/asylum-debug-hwla) records the
buses of the user CPU of the cluster 0, after the compare or the vote.

- Trigger: an injection reaches the CPU, from a push button or from INJECT. One injection gives one
  capture, with or without safety.
- Samples: one is stored when a probe changes. A capture has `HWLA_DEPTH` samples, and
  `HWLA_PRE_TRIGGER` of them are before the trigger.
- The HWLA is armed again after each capture. It keeps running during a reset of the user SoC.

| Name | Probes | Signal |
|------|--------|--------|
| `dcs`, `dre`, `dwe`, `dready` | 0, 1, 2, 3 | Data bus: select, read, write, ready |
| `daddr` | 11:4 | Address of the data bus |
| `dwdata`, `drdata` | 19:12, 27:20 | Data written, data read (0 out of a read) |
| `ics` | 28 | Instruction read. The instruction comes in the next cycle |
| `iaddr` | 38:29 | Address of the instruction, in words |
| `idata` | 56:39 (OpenBlaze8), 70:39 (WardRV) | Instruction |
| `diff` | 59:57 (OpenBlaze8), 73:71 (WardRV) | Difference flags |

`HWLA_LINK` chooses how the captures leave the SoC:

| `HWLA_LINK` | Path | Time for a capture of 12288 bytes |
|-------------|------|-----------------------------------|
| `"uart"` | `debug_uart_tx_o`, and the TX pad in mode `01`, at `HWLA_BAUD_RATE` | 12.8 s at 9600 baud, 1.1 s at 115200 baud |
| `"jtag"` | A TAP of the JTAG chain. The capture waits in the HWLA until it is read | In mode `10` at 1 MHz, less than 1 s of scans, plus one USB exchange per byte. In mode `11` at 9600 baud, about 10 minutes (estimated) |

12288 bytes are 1024 samples of WardRV with a timestamp of 16 bits (12 bytes each). A sample of
OpenBlaze8 has 10 bytes.

### Read a capture on the UART

Use the target `emu_ng_medium_soc3_wardrv_fsm_fault_debug`, set S5 S6 to `0 1`, start the script, then
push S8 (error in the copy 0):

```bash
H=$(echo build/asylum_soc_PicoSoC_*/emu_ng_medium_soc3_wardrv_fsm_fault_debug-nxmap/hwla)
tools/hwla/hwla_capture.sh -d /dev/ttyUSB0 -n 1               # writes capture.bin
python3 $H/hwla2vcd.py capture.bin --args-file $H/hwla_wardrv_fsm.args -o capture.vcd
gtkwave capture.vcd
```

- The build directory of each target has the tool `hwla2vcd.py` and the argument files of
  [tools/hwla](../tools/hwla), with the names of the probes and the generics of the board targets.
- For other generics, give the options after the file: they replace the ones of the file. For
  example `-d 64 -p 32`.
- For OpenBlaze8, use `hwla_openblaze8.args`, and `-s 10240` with `hwla_capture.sh`.
- `hwla_capture.sh` appends to `capture.bin`: remove the file before a new capture.

### Read a capture through JTAG

Use the target `emu_ng_medium_soc3_wardrv_fsm_fault_debug_hwla_jtag` and OpenOCD, then in its console:

```
> picosoc_inject 0x2
> picosoc_inject 0x0
> picosoc_hwla_status
> picosoc_hwla_dump capture.bin
```

- `picosoc_hwla_status` ends with `a capture is waiting` after the trigger, and with
  `nothing to read` before it.
- `picosoc_hwla_dump` reads one capture of 12288 bytes by default. It stops when no byte comes for
  10 s. With OpenBlaze8, give the size: `picosoc_hwla_dump capture.bin 1 10240`.
- A file name that ends with `.hex` gives a text file: add `--format hex` to `hwla2vcd.py`. The
  command also writes text when the Tcl of OpenOCD cannot write binary files.

### Example of a capture

An error in the copy 1 of a WardRV in lock-step, just after the program wrote `0x96` to LED0
(`daddr` = `0A`). The compare sees the error a few cycles after the injection: `diff(0)` rises. The
trigger, on the injection, is not drawn.

![HWLA capture around a fault](PicoSoC-hwla-fault.svg)
