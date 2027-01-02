# Firmware of PicoSoC

The programs of PicoSoC are in [esw/](../esw/). A program is compiled into the ROM of the SoC when a
target is built: a target always runs the same program.

## Table of Contents

1. [Programs](#programs)
2. [Add a program](#add-a-program)
3. [Programs of one peripheral](#programs-of-one-peripheral)
4. [Drivers](#drivers)
5. [Limits of the compilers](#limits-of-the-compilers)

## Programs

| File | Program |
|------|---------|
| [esw/demo/user_identity.c](../esw/demo/user_identity.c), [.psm](../esw/demo/user_identity.psm) | LED0 = switches, in C and in OpenBlaze8 assembler. `-DINVERT_SWITCH` inverts the switches (C) |
| [esw/demo/user.c](../esw/demo/user.c) | LED0 = switches, LED1 counts the interrupts of the user button, UART echo by interrupt. One UART line per loop: loop counter, switches, one SPI byte, results of a spinlock and a mailbox test |
| [esw/demo/user_loop.c](../esw/demo/user_loop.c) | LED0 = switches, and one UART line per loop, `Loop <loop number> <pseudo random number>`. The numbers are the same after every reset, so a wrong or missing line shows an error (WardRV) |
| [esw/demo/user_hello.c](../esw/demo/user_hello.c) | Several clusters: each CPU prints `CPU <number> - Loop <counter>` under the spinlock. LED0 shows the shared counter, LED1 the CPUs seen (WardRV) |
| [esw/protocol/user_modbus_rtu.c](../esw/protocol/user_modbus_rtu.c) | Modbus RTU server on the UART, slave `0x5A`: functions `0x03` (read) and `0x06` (write) of any address of the SoC |
| [esw/test/](../esw/test/) | [One program per peripheral](#programs-of-one-peripheral) |
| [esw/system/supervisor.c](../esw/system/supervisor.c) | Program of the supervisor. `-DSAFETY_TMR` for TMR |
| [esw/system/dummy.c](../esw/system/dummy.c) | Empty program, for the ROM of a supervisor that is not used |

`user.c` prints `KO` and stops when its mailbox test fails. With several clusters, only the cluster 0
runs this test.

## Add a program

Two entries of [PicoSoC.core](../PicoSoC.core) are needed: a generator compiles the program, and a
target uses it. This example adds a program for WardRV, on the NG-MEDIUM board without supervisor
and without safety:

1. Write the program, for example from the shortest one:

   ```bash
   cp esw/demo/user_identity.c esw/demo/my_app.c
   ```

2. Add its generator in the section `generate:`

   ```yaml
     gen_rv32i_my_app :
       generator : rvcc_gen
       parameters :
         file         : esw/demo/my_app.c
         type         : c
         entity       : ROM_user
         cflags       : -Iesw/include --verbose -DHAVE_UART -DCLOCK_FREQ=12500000 -DBAUD_RATE=9600
         logical_name : asylum
   ```

3. Add its target in the section `targets:`, just after `emu_ng_medium_soc1_wardrv_fsm_user_loop`:

   ```yaml
     emu_ng_medium_my_app:
       << : *emu_ng_medium_default
       description       : My program on the NG-MEDIUM board
       generate          : [gen_rv32i_my_app,gen_rv32i_supervisor_c_dummy]
       parameters        : *cfg_ng_medium_wardrv_fsm
       parameters_append :
         - SUPERVISOR=false
         - USER_SAFETY=none
         - USER_FAULT_INJECTION=false
         - DEBUG_ENABLE=false
   ```

4. Update the list of the targets, then build:

   ```bash
   make mk/targets.txt
   make emu_ng_medium_my_app
   ```

For a simulation, copy a `sim_*` target in the same way, for example
`sim_soc1_wardrv_fsm_c_identity`. Its scenario `switch` checks that LED0 follows the switches. For
your own checks, [add a scenario](../sim/README.md#add-a-scenario).

| Option of `cflags` | Role |
|--------------------|------|
| `-Iesw/include` | Drivers and address maps |
| `-DHAVE_UART` | Enables the UART driver. Without it, its functions do nothing |
| `-DCLOCK_FREQ=<Hz>` | Frequency of the SoC: the value of `FSYS_INT` |
| `-DBAUD_RATE=<baud>` | Baud rate of the UART: the value of `USER_BAUD_RATE` |
| `-DHAVE_SPI`, `-DHAVE_SPI_MEMORY` | Enables the SPI driver, and the use of an SPI flash in `user.c` |
| `-Dpicoblaze` | Mandatory for OpenBlaze8 |
| `--all-callee-saves` | OpenBlaze8: shorter program when it has many functions. Only `user_modbus_rtu.c` needs it to fit in the ROM. Read the [warning](#limits-of-the-compilers) first |

For OpenBlaze8, use the generator `pbcc_gen` with `-Dpicoblaze`. In the target, use the supervisor
program `gen_picoblaze3_supervisor_c_dummy` and the parameters `*cfg_ng_medium_openblaze8`. Every
parameter of the two generators:
[asylum-utils-generators](https://github.com/deuskane/asylum-utils-generators).

The compiled program is in the cache of FuseSoC,
`~/.cache/fusesoc/generator_cache/asylum_soc_PicoSoC-<generator entry>_*/`. For WardRV, the file
`build/<file>.lst` shows the assembler code next to the C code. For OpenBlaze8, it is `<file>.psm`.

## Programs of one peripheral

These programs test one peripheral each. They are also the shortest examples of its use in C:
registers, pins and interrupt. A program prints `PASS` on the UART, or `FAIL <step>` and stops. Each
one has its scenario in the [simulation](../sim/README.md#scenarios).

| Program | What it shows |
|---------|---------------|
| [test_gpio.c](../esw/test/test_gpio.c) | Directions, LEDs, switches, interrupt on the edges of the switches |
| [test_uart.c](../esw/test/test_uart.c) | Transmission, reception by polling and by interrupt |
| [test_spi.c](../esw/test/test_spi.c) | Prescaler, commands of a flash: status, page program, read |
| [test_timer.c](../esw/test/test_timer.c) | Periodic interrupt, stop of the timer |
| [test_crc.c](../esw/test/test_crc.c) | CRC16 of a text and of a Modbus request |
| [test_spinlock.c](../esw/test/test_spinlock.c) | Take and release of the 2 locks |
| [test_gic.c](../esw/test/test_gic.c) | Interrupt masked, then enabled |
| [test_ram.c](../esw/test/test_ram.c) | RAM1, RAM2 and the unused addresses (WardRV) |
| [test_i2c.c](../esw/test/test_i2c.c) | Master write and read, address without slave, then slave |
| [test_pwm.c](../esw/test/test_pwm.c) | Prescaler, period, duty cycle |
| [test_spi_it.c](../esw/test/test_spi_it.c) | Read of a flash by interrupt |
| [test_i2c_it.c](../esw/test/test_i2c_it.c) | Master and slave by interrupt: end of the commands, NACK, bytes received and sent, end of a slave transfer |
| [test_mailbox.c](../esw/test/test_mailbox.c) | Requests and answers between 2 clusters, by interrupt |

## Drivers

The drivers are macros on 8-bit accesses, the same for both CPUs. They use the register names of the
headers generated for each IP (`<X>_csr.h`).

| Header | Content |
|--------|---------|
| `addrmap_user.h`, `addrmap_supervisor.h` | Base addresses, interrupt masks. They include the other headers |
| `cpu.h` | `PORT_WR`, `PORT_RD`, `ISR_FCT`, `interrupt_setup`, `interrupt_enable`, `interrupt_disable`, `cpu_nop`, `cpu_hartid` (number of the cluster, 0 with OpenBlaze8) |
| `gpio.h`, `gic.h`, `timer.h`, `crc.h`, `pwm.h`, `spinlock.h`, `mailbox.h` | One header per peripheral |
| `uart.h` | `uart_setup`, `putchar`, `puthex`, `getchar` |
| `spi.h`, `i2c.h` | Flash commands; I2C master commands and slave data |
| `modbus_rtu.h` | Frames of the Modbus server |
| `test.h` | `test_check` and `test_pass` of the programs of one peripheral |

[tools/modbus/addrmap_user.hjson](../tools/modbus/addrmap_user.hjson) repeats the base addresses for
the Modbus scripts. A change of the address map is made in three files: this one,
[PicoSoC_pkg.vhd](../hdl/PicoSoC_pkg.vhd) and `addrmap_user.h`.

## Limits of the compilers

WardRV (`rvcc_gen`, GCC):

- The program is limited to 1024 instructions of 32 bits.
- The global variables and the stack share RAM1, 128 bytes. A program with global variables must set
  the parameter `stack_size` of the generator, because the default value takes the 128 bytes.
- No text constant, no constant table and no global variable with an initial value: the link stops
  with an error. Set the values in the code.

OpenBlaze8 (`pbcc_gen`, SDCC):

- The program is limited to 1024 instructions of 18 bits. A longer program does not stop the build:
  the log shows `Invalid address`, and the end of the program is lost.
- The variables and the data stack are in the memory of the CPU, not in RAM1.

> [!WARNING]
> The compiler can write wrong code without any message, above all with `--all-callee-saves`: a
> register first used in a loop or a branch is saved there, but restored once. The data stack then
> moves at each turn, and can overwrite a variable. `user_modbus_rtu.c` is hit: on OpenBlaze8, it
> stops answering after about 40 frames (simulated). The cases, and what to write instead:
> [Check the generated code](https://github.com/deuskane/asylum-processor-OpenBlaze8/blob/main/doc/programming-in-c.md#check-the-generated-code).
