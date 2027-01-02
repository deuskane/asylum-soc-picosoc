# Simulation of PicoSoC

How the testbenches of PicoSoC are built, what they check, and how good they are at finding errors.
How to run a target or a list of scenarios is in the
[verification flow](https://github.com/deuskane/asylum-project/blob/main/doc/verification.md) of the
Asylum project.

## Table of Contents

1. [Targets](#targets)
2. [Scenarios](#scenarios)
3. [When a scenario applies](#when-a-scenario-applies)
4. [Notes on the scenarios](#notes-on-the-scenarios)
5. [Testbench tb_PicoSoC](#testbench-tb_picosoc)
6. [Add a scenario](#add-a-scenario)
7. [OpenOCD and GDB co-simulation](#openocd-and-gdb-co-simulation)
8. [Mutation testing](#mutation-testing)

## Targets

A target fixes the programs of the ROMs and the generics of the SoC. Its name gives them:
`sim_<configuration>_<cpu>[_fault]_<program>[_<scenario>]`, for example
`sim_soc3_wardrv_fsm_fault_c_user`. The [configurations](../README.md#configuration) are `soc1` to
`soc5`, and `soc3x2` has 2 clusters. [mk/targets.txt](../mk/targets.txt) lists the targets with their
description.

These five targets only build the testbench. Use them to run your own list of scenarios:

| Target | Configuration |
|--------|---------------|
| `_sim_soc4_openblaze8_fault_c_user` | OpenBlaze8, supervisor, TMR, fault injection |
| `_sim_soc4_openblaze8_fault_c_user_modbus_rtu` | The same with the Modbus server |
| `_sim_soc3_wardrv_fsm_fault_c_user_uart_jtag` | WardRV, supervisor, lock-step, fault injection, 3 TAPs |
| `_sim_soc3_wardrv_fsm_fault_c_user_uart_hwla_jtag` | The same with the HWLA captures in the JTAG chain, 4 TAPs |
| `_sim_tap` | `PicoSoC_tap` alone |

- Most targets use a board clock of 25 MHz, a SoC at 12.5 MHz and a UART at 921600 baud.
- The targets of the scenarios `hwla` and `hwla_tap` use a SoC at 1.152 MHz, 10 cycles per bit at
  115200 baud: the capture is shorter to simulate.

## Scenarios

[picosoc/tb_PicoSoC.vhd](picosoc/tb_PicoSoC.vhd) tests `PicoSoC_top` while it runs a program. It
drives the switches, the buttons, the UART and the JTAG pads, and checks the LEDs, the UART lines and
the debug functions:

| Scenario | Checks |
|----------|--------|
| `switch` | LED0 follows the switches, no difference flag |
| `it_user` | One interrupt per short pulse of `it_user_i`, at least one for a long pulse, counted on LED1 |
| `uart` | Banner, echo by interrupt and 6 lines of `user.c`, character by character |
| `sequence` | Lines of `user_loop.c` against a reference model |
| `inject_cpu` | `user_loop.c` goes on after an injection inside the copy 0 of the CPU |
| `fault_lock_step` | Each error resets the user SoC once and is counted by the supervisor |
| `fault_tmr` | A first error is hidden by the vote, the second one resets the user SoC |
| `fault_diff` | Without supervisor, an error in CPU0 sets the difference flags on `led_diff_o` |
| `hwla` | Capture triggered by `inject_error_i`: trigger position, timestamps, bus values, difference flags |
| `hwla_tap` | The same capture, triggered by the JTAG register INJECT |
| `hello` | Several clusters print in turn under the spinlock, each with its own number |
| `pad_mux` | The 4 functions of the UART pads, and which pads the SoC drives in each one |
| `jtag_chain` | IDCODE of every TAP in the order of the chain, and BYPASS |
| `jtag_inject` | Error injected by INJECT, difference flags read back |
| `jtag_inject_cpu` | Injection inside each CPU copy: no difference flag, the program goes on |
| `jtag_status` | STATUS against the pins, the resets and the flags of the HWLA |
| `jtag_cpu_user` | Halt, resume and reset of the user CPU by its debug unit; the copies stay equal |
| `jtag_cpu_supervisor` | The same for the supervisor CPU; halted, it does not see an error |
| `bitbang_chain` | JTAG over the UART: IDCODEs and BYPASS |
| `bitbang_inject` | JTAG over the UART: INJECT, then the reset by the supervisor |
| `bitbang_cpu` | JTAG over the UART: halt and resume of the user CPU |
| `jtag_last` | TDO is driven when the last stages of the chain have no TAP |
| `jtag_glitch` | The TAPs keep their state when TCK bounces on every edge |
| `trap_cpu0` | A request of one cycle in CPU0 is kept until its detection, then cleared |
| `trap_cpu1` | The same in CPU1 |
| `trap_reset` | A request made during a reset of the user SoC is injected after it |
| `trap_tap` | Without safety, a write of 0 in INJECT ends the injection |
| `test_gpio` | GPIO: registers, pins, interrupt on the edges of the switches |
| `test_uart` | UART: registers, transmission, reception by polling and by interrupt |
| `test_spi` | SPI: registers, status, page program and read of a flash model |
| `test_timer` | Timer: registers, period and end of the interrupts |
| `test_crc` | CRC: registers and CRC16 of three messages |
| `test_spinlock` | Spinlock: take, release and independence of the 2 locks |
| `test_gic` | GIC: event kept while masked, interrupt once enabled |
| `test_ram` | RAM1, RAM2 and the unused addresses |
| `test_mailbox` | Mailbox: FIFO flags, then requests and answers between 2 clusters by interrupt |
| `test_i2c` | I2C: master write and read, NACK, SCL frequency, slave write and read |
| `test_pwm` | PWM: registers, period and duty cycle on the pin |
| `test_spi_it` | SPI interrupt: nothing while masked, then a flash read byte by byte, and its end |
| `test_i2c_it` | I2C interrupt: nothing while masked, then master write, NACK, slave write and read |

[modbus_rtu/tb_PicoSoC_modbus_rtu.vhd](modbus_rtu/tb_PicoSoC_modbus_rtu.vhd) tests `PicoSoC_top` with
the Modbus RTU server [user_modbus_rtu.c](../esw/protocol/user_modbus_rtu.c). It is the Modbus master
on the UART. It runs on `soc1` to `soc4`:

| Scenario | Checks |
|----------|--------|
| `basic` | LED0 written and read back, switches read, frame to another slave ignored, broadcast |
| `fault_lock_step` | Each error resets the user SoC, counted by the supervisor |
| `fault_tmr` | A first error is hidden and the server still answers, the second one resets the user SoC |
| `sequence` | Each switch alone read, then written to LED0 |

[tap/tb_PicoSoC_tap.vhd](tap/tb_PicoSoC_tap.vhd) tests `PicoSoC_tap` alone with a JTAG BFM:

| Scenario | Checks |
|----------|--------|
| `inject` | Requests outside the CPUs, difference flags read back |
| `inject_cpu` | Each of the 12 bits inside the CPUs, alone and together |

## When a scenario applies

The testbench stops with an error before the first scenario when a name of `TESTS_LIST` is unknown, or
does not apply to the program and to the configuration.

| Scenarios of `tb_PicoSoC` | Program | Configuration |
|---------------------------|---------|---------------|
| `switch` | All, but `user_hello.c` and `test_*.c` | All |
| `it_user` | `user.c` | All |
| `uart`, `pad_mux` | `user.c` with `HAVE_UART` | All |
| `sequence` | `user_loop.c` | All |
| `inject_cpu` | `user_loop.c` | Fault injection, `DEBUG_ENABLE` |
| `fault_lock_step`, `trap_cpu0`, `trap_cpu1` | `user.c` | Supervisor, lock-step, fault injection |
| `fault_tmr` | `user.c` | Supervisor, TMR, fault injection |
| `fault_diff` | `user.c` | No supervisor, lock-step or TMR, fault injection |
| `hwla`, `hwla_tap` | `user.c` | No supervisor, fault injection, `DEBUG_ENABLE` |
| `hello` | `user_hello.c` | All |
| `jtag_chain`, `bitbang_chain`, `jtag_glitch` | `user.c` | At least one TAP |
| `jtag_inject` | `user.c` | `DEBUG_ENABLE`, fault injection. With a supervisor, lock-step only |
| `jtag_inject_cpu`, `jtag_status` | `user.c` | `DEBUG_ENABLE` |
| `jtag_cpu_user`, `bitbang_cpu`, `jtag_last` | `user.c` | `USER_CPU_DEBUG_ENABLE` |
| `jtag_cpu_supervisor` | `user.c` | `SUPERVISOR_CPU_DEBUG_ENABLE` |
| `bitbang_inject` | `user.c` | `DEBUG_ENABLE`, supervisor, lock-step, fault injection |
| `trap_reset` | `user.c` | As `trap_cpu0`, and `SUPERVISOR_CPU_DEBUG_ENABLE` |
| `trap_tap` | `user.c` | No safety, fault injection, `DEBUG_ENABLE`, `USER_CPU_DEBUG_ENABLE` |
| `test_<ip>` | `test_<ip>.c` | All. `test_mailbox`: 2 clusters |

The Modbus scenarios `basic` and `sequence` always apply. `fault_lock_step` and `fault_tmr` need a
supervisor, fault injection and their safety.

## Notes on the scenarios

- `fault_tmr` injects requests of one clock cycle in this order: copy 0 (hidden), copy 1 (reset),
  copy 2 (hidden), copy 2 again (kept until the next reset, then hidden), copy 1 (reset), copy 0
  (reset), copy 1 (hidden).
- `hwla` checks every sample: the bus access before the trigger, the position and the time of the
  trigger, the timestamps, the instructions against a copy of the ROM. One injection must give one
  capture. The two links give the same samples.
- `inject_cpu` writes the mask `TB_INJECT_CPU` in the bits [7:4] of INJECT. The CPUs of PicoSoC ignore
  it, so the lines of `user_loop.c` go on. With a hardened CPU, the scenario passes when the CPU
  corrects the error, and fails when it only detects it. The three targets
  `sim_soc1_wardrv_fsm_fault_c_user_loop_inject_cpu_*` use the masks 1, 8 and 12. They have a
  supervisor, although their name says `soc1`.
- `jtag_glitch` makes TCK bounce on both edges of each bit. It fails if a TAP takes TCK directly from
  the pad.
- `jtag_last` uses the JTAG configuration of the board target `emu_ng_medium_soc1_wardrv_fsm`: only
  the first stage of the chain has a TAP.
- `test_<ip>`: the program does most of the checks, see
  [Programs of one peripheral](../doc/firmware.md#programs-of-one-peripheral). The testbench checks
  the pins, and stops on a line `FAIL <step>`.

## Testbench tb_PicoSoC

- The UART pads have pull-ups and a model of the USB cable: a UART in the UART modes, a JTAG probe in
  the JTAG mode, the bytes of OpenOCD in the mode JTAG over the UART. The BFMs come from
  [asylum-verification-uvvm](https://github.com/deuskane/asylum-verification-uvvm).
- An SPI flash model can be connected (`SPI_MODEL = m25p40` or `s25fl512s`), loaded with
  [mem/memory.mem](mem/memory.mem). The I2C bus has a slave and a master model.
- [wave/waves.gtkw](wave/waves.gtkw) and [wave/cpus.gtkw](wave/cpus.gtkw) are GTKWave setups.

| Generic | Default | Description |
|---------|---------|-------------|
| `TESTS_LIST` | empty | Scenarios to run, separated by `,`. Empty: no check |
| `FIRMWARE` | `user` | Program of the ROM: `identity`, `user`, `user_uart`, `user_uart_spi`, `user_uart_spi_mem`, `user_loop`, `hello` or `test_<ip>`. It must be the program of the target |
| `TB_WATCHDOG` | `10_000` | Limit of each wait, in cycles of `clk_i` |
| `SPI_MODEL` | `none` | SPI flash model |
| `TB_INJECT_CPU` | `1` | Mask of the scenario `inject_cpu` |

The other generics are the ones of `PicoSoC_top`.

## Add a scenario

Follow [Add a scenario](https://github.com/deuskane/asylum-project/blob/main/doc/verification.md#add-a-scenario)
of the verification flow. In PicoSoC, also say in the function `test_applies` of
[picosoc/tb_PicoSoC_tests_pkg.vhd](picosoc/tb_PicoSoC_tests_pkg.vhd) which programs and configurations
it needs.

To test a new peripheral, write its program `esw/test/test_<ip>.c`:

1. Check each step with `test_check(step, condition)` of [test.h](../esw/include/test.h), and end with
   `test_pass`.
2. Add `test_<ip>` to `C_INTEGRATION` in `tb_PicoSoC_tests_pkg.vhd`. If the testbench must drive or
   check pins, add a package for the scenario. Otherwise the testbench only waits for `PASS`.
3. Add one [generator](../doc/firmware.md#add-a-program) and one target per CPU, with the names of the
   other `test_<ip>`.

## OpenOCD and GDB co-simulation

[openocd/tb_PicoSoC_openocd.vhd](openocd/tb_PicoSoC_openocd.vhd) connects the real OpenOCD and GDB to
the pads of `PicoSoC_top`. The kit of
[asylum-verification-uvvm](https://github.com/deuskane/asylum-verification-uvvm/blob/main/doc/openocd-cosimulation.md)
makes the link. The OpenOCD files are the ones of the board, in [tools/openocd/](../tools/openocd/).

The testbench checks that LED0 follows the switches before and after the session. In between, a script
does the checks:

| Target | Script | Checks |
|--------|--------|--------|
| `sim_soc1_wardrv_fsm_c_user_openocd_generic` | GDB, [picosoc.py](openocd/picosoc.py) | Chain of 1 TAP found by `picosoc.cfg`; GDB halts and resumes the user CPU |
| `sim_soc2_wardrv_fsm_fault_c_user_openocd_jtag` | GDB, [picosoc.py](openocd/picosoc.py) | The same with a chain of 2 TAPs given to `picosoc.cfg`; then an error is injected, and its difference flag read |
| `_sim_soc2_wardrv_fsm_fault_c_user_openocd_bitbang` | GDB, [picosoc.py](openocd/picosoc.py) | The same through JTAG over the UART |
| `sim_soc1_wardrv_fsm_c_user_openocd_discover`, `sim_soc3x2_wardrv_fsm_c_user_openocd_discover` | [discover_check.cfg](openocd/discover_check.cfg) | `discover.cfg` prints the chain of 1 TAP, and of 4 TAPs |
| `sim_soc3x2_wardrv_fsm_c_user_openocd_chain` | [chain.cfg](openocd/chain.cfg) | Chain of 4 TAPs given: IDCODEs, then halt and resume of the 3 CPUs |
| `sim_soc3x2_wardrv_fsm_c_user_openocd_generic` | [generic_check.cfg](openocd/generic_check.cfg) | Chain of 4 TAPs found by `picosoc.cfg`: names, halt and resume of the 3 CPUs, INJECT, short commands |
| `sim_soc3_wardrv_fsm_fault_c_user_openocd_hwla` | [hwla_check.cfg](openocd/hwla_check.cfg) | HWLA capture triggered and read through JTAG, then decoded by `hwla2vcd.py` |

- They need `gcc`, `openocd` and `gdb-multiarch`, all in the image `asylum-env`.
- Run one co-simulation at a time per host: they use the TCP ports 9824, 3333 and 6666.
- A run takes 2 to 4 minutes. The one of JTAG over the UART takes 18 to 34 minutes: its name starts
  with `_`, so it is not in the CI.
- With the JTAG pins, TCK is `FSYS_INT / 8`, the limit of the [JTAG timing](../doc/debug.md#jtag-timing).
- When the testbench finds an error, the logs `openocd.log` and `gdb.log` stay in the build directory
  of the target.

Two behaviours of OpenOCD 0.12 to know when you write a script:

- It polls the CPUs between two commands, and this changes the instruction of their TAP. Stop the poll
  around an `irscan` and its `drscan`, as `picosoc_inject` does.
- It cannot rename a TAP that it found: the TAPs are `auto0.tap`, `auto1.tap`... Only the CPUs have the
  names of PicoSoC.

## Mutation testing

The testbenches were checked by mutation: a small change of the RTL, of a program or of a script (a
mutant) must make at least one scenario fail. Each scenario was run alone.

| Mutants | Number | Killed |
|---------|--------|--------|
| SoC: address decoding, interrupts, compare, vote, supervisor, reset, clock, clusters | 33 | 31 |
| `cpu_safety`: copies compared or voted, delays, polarities, compared outputs | 14 | 9 |
| Programs of one peripheral: base addresses, drivers, pins, interrupt lines, stimuli | 45 | 45 |
| The same for the I2C and the PWM | 40 | 39 |
| Trap of the fault injection: no trap, wrong clear, wrong reset | 5 | 5 |
| Injection inside the CPUs: pulse, copies swapped, bit 3, trigger | 4 | 4 |
| UART pads and JTAG: selection, output enables, order of the chain, INJECT, STATUS | 30 | 27 |
| Selection of the pads by `debug_mux_sel_i` | 2 | 2 |
| CPU debug units: JTAG pins of each copy, delay, order of the chain, compare, vote | 10 | 6 |
| TCK taken from the pad by one or all the TAPs | 5 | 5 |
| JTAG over the UART, vote, probe `ics` | 13 | 13 |
| HWLA: trigger, probes, generics, baud rate | 21 | 21 |
| HWLA: trigger on the difference flags, probes `diff` | 2 | 2 |
| HWLA through JTAG, flags in STATUS | 7 | 7 |
| UARTs of the HWLA and of JTAG over the UART: a direction removed | 3 | 3 |
| Co-simulation: pads, INJECT, chain, discovery, scripts | 14 | 14 |

Some errors are seen by one scenario only:

- A TDO enable lost in a stage without TAP: `jtag_last`.
- TCK without synchronizer: `jtag_glitch`.
- A trap cleared by the level of the flags, and not by their edge: `fault_tmr`.
- A trigger on the difference flags: `hwla` and `hwla_tap` without safety.

The survivors cannot be seen with the errors that the SoC can inject:

- An injected error flips a bit of an instruction, so the copies differ on several outputs at the same
  time. Removing one output from the compare changes nothing: the data bus, `ics`, the interrupt
  acknowledge, the bus request. They stay different after the error, so a difference flag that is not
  sticky is not seen either.
- An injected error does not reach the debug units, so their outputs (TDO, `ndmreset`, debug memory)
  always agree: no compare and no vote give the same result.
- The user UART receives 0 instead of 1 while it does not own the pads: only its echo changes, and it
  is not sent.
- In the I2C program, the slave waits for `slave_addressed` instead of `slave_read`: the result is the
  same.
