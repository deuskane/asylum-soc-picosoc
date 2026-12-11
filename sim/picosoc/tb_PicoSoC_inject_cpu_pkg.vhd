-------------------------------------------------------------------------------
-- Title      : tb_PicoSoC_inject_cpu_pkg
-- Project    : PicoSoC
-------------------------------------------------------------------------------
-- File       : tb_PicoSoC_inject_cpu_pkg.vhd
-- Author     : Mathieu Rosiere
-------------------------------------------------------------------------------
-- Description: Scenario inject_cpu of tb_PicoSoC, from reset (firmware
--              user_loop, DEBUG_ENABLE, fault injection) : an error injected
--              inside the CPU copy 0 while user_loop.c runs, for the labs
--              that harden WardRV (inject_i of cpu_wrapper : bits 1:0 e.g.
--              the copies of the PC, bits 3:2 e.g. 1 or 2 bits of a word of
--              the register file) :
--              * the first 2 Loop lines are the reference (UART pads in
--                mode 00)
--              * UART pads to the JTAG pins (debug_mux_sel_i 10), the HWLA
--                is armed (STATUS) ; INJECT written with the mask
--                cfg.inject_cpu (TB_INJECT_CPU, 4 bits) in [7:4] (CPU copy
--                0 : a level on inject_i of its cpu_wrapper), held
--                C_INJECT_HOLD (100 us : the firmware mostly waits for the
--                UART, a short injection falls in a store and is not used),
--                then 0 ; the injection reached the CPUs : the HWLA is triggered
--                (STATUS : a mask of 0 would not trigger it)
--              * UART pads back to the user UART : the Loop lines go on in
--                sequence (the lines of the JTAG time are lost : the next
--                complete line is a reference line of a loop number >= 2,
--                not a restart from the loop 0), then C_NB_LINES more
--                reference lines ; LED0 = switches ; led_diff_o stays 000
--                (no reset of the user SoC by the supervisor)
--              With the reference CPU (inject_i unused) the scenario
--              passes ; with a hardened CPU it passes when the error is
--              corrected (one TMR copy of the PC, one bit of an ECC word)
--              and fails when the CPU reports it (parity, two bits of an
--              ECC word : a reset of the user SoC, the lines restart from
--              the loop 0) or when the error derails the firmware (no
--              protection, two wrong TMR copies : not reported, the vote is
--              wrong)
-------------------------------------------------------------------------------
-- Copyright (c) 2026
-------------------------------------------------------------------------------
-- Revisions  :
-- Date        Version  Author   Description
-- 2026-11-28  1.0      mrosiere Created
-- 2026-12-11  1.1      mrosiere Injection inside the CPUs : a level, held
--                               C_INJECT_HOLD (100 us) before the write of 0
-------------------------------------------------------------------------------

library ieee;
use     ieee.std_logic_1164.all;
use     ieee.numeric_std.all;

library uvvm_util;
context uvvm_util.uvvm_util_context;

library asylum_uvvm;
use     asylum_uvvm.jtag_bfm_pkg.all;

library asylum;
use     asylum.PicoSoC_pkg.all;

library work;
use     work.tb_PicoSoC_bfm_pkg.all;
use     work.tb_PicoSoC_jtag_pkg.all;
use     work.tb_PicoSoC_sequence_pkg.all;

package tb_PicoSoC_inject_cpu_pkg is

  -- Error injected inside the CPU copy 0 while user_loop.c runs
  procedure run
    (constant cfg      : in    t_tb_cfg
    ;signal   clk      : in    std_logic
    ;signal   switch   : out   std_logic_vector
    ;signal   mux_sel  : out   std_logic_vector
    ;signal   led0     : in    std_logic_vector
    ;signal   led_diff : in    std_logic_vector
    ;signal   uart_tx  : in    std_logic
    ;signal   jtag_if  : inout t_jtag_if
    );

end package tb_PicoSoC_inject_cpu_pkg;

package body tb_PicoSoC_inject_cpu_pkg is

  procedure run
    (constant cfg      : in    t_tb_cfg
    ;signal   clk      : in    std_logic
    ;signal   switch   : out   std_logic_vector
    ;signal   mux_sel  : out   std_logic_vector
    ;signal   led0     : in    std_logic_vector
    ;signal   led_diff : in    std_logic_vector
    ;signal   uart_tx  : in    std_logic
    ;signal   jtag_if  : inout t_jtag_if
    ) is
    constant C_SW      : std_logic_vector(8-1 downto 0) := x"3C";
    constant C_TAP     : natural  := cfg.jtag.inject;
    constant C_LINE    : t_loop_line := loop_line(0);

    -- Flags of the HWLA in STATUS (from the LSB : arm, armed, triggered,
    -- sending), above the resets, switches, led_diff, LED1 and LED0
    constant C_ARMED   : std_logic_vector(4-1 downto 0) := "0011";
    constant C_INJECT_HOLD : time := 100 us; -- Duration of the injection (the firmware mostly waits for the UART)
    variable v_status  : std_logic_vector(4+2+8+3+8+8-1 downto 0);
    variable v_flags   : std_logic_vector(4-1 downto 0);

    variable v_read    : std_logic_vector(16-1 downto 0);
    variable v_write   : std_logic_vector(16-1 downto 0);
    variable v_line    : string(1 to 64);
    variable v_len     : natural;
    variable v_ok      : boolean;
    variable v_found   : boolean := false;
    variable v_loop    : natural := 0;
    variable v_t0      : time;

    -- STATUS scans until the flags of the HWLA are (eq) or are no longer
    -- (not eq) C_ARMED, at most 100 scans ; returns the flags
    procedure read_hwla
      (constant eq     : in  boolean
      ;variable flags  : out std_logic_vector(4-1 downto 0)
      ) is
    begin
      jtag_write_ir(ir_value => PICOSOC_JTAG_IR_STATUS, msg => "STATUS", jtag_if => jtag_if, scope => C_TB_SCOPE, config => jtag_config(cfg, C_TAP));
      for i in 1 to 100 loop
        jtag_scan_dr(data_value => (v_status'range => '0'), data_out => v_status, msg => "STATUS", jtag_if => jtag_if, scope => C_TB_SCOPE, config => jtag_config(cfg, C_TAP));
        exit when (v_status(v_status'high downto v_status'high-3) = C_ARMED) = eq;
      end loop;
      flags := v_status(v_status'high downto v_status'high-3);
    end procedure;

    -- Loop number of a line "Loop xxxxxxxx xxxxxxxx" (8 hexadecimal digits)
    impure function loop_number
      (line : string
      ) return natural is
      variable v_n : natural := 0;
      variable v_d : natural;
    begin
      for i in 6 to 13 loop
        case line(line'left+i-1) is
          when '0' to '9' => v_d := character'pos(line(line'left+i-1)) - character'pos('0');
          when 'A' to 'F' => v_d := character'pos(line(line'left+i-1)) - character'pos('A') + 10;
          when others     => v_d := 0;
        end case;
        v_n := v_n * 16 + v_d;
      end loop;
      return v_n;
    end function;
  begin
    log(ID_SEQUENCER, "inject_cpu : INJECT [7:4] = 0x" & to_hstring(std_logic_vector(to_unsigned(cfg.inject_cpu, 4))) &
                      " (inside the CPU copy 0) while user_loop.c runs, the Loop lines go on", C_TB_SCOPE);
    if cfg.inject_cpu < 1 or cfg.inject_cpu > 15
    then
      alert(TB_ERROR, "TB_INJECT_CPU = " & integer'image(cfg.inject_cpu) & " : a mask of 4 bits, 1 to 15", C_TB_SCOPE);
    end if;
    v_t0 := now;
    set_slv    (C_SW, clk, switch);
    check_lines(0, 2, "from reset", uart_tx, cfg);

    -- UART pads to the JTAG pins ; HWLA armed
    set_slv    (C_MUX_JTAG, clk, mux_sel);
    chain_reset(cfg, jtag_if);
    read_hwla  (true, v_flags);
    check_value(v_flags, C_ARMED, ERROR, "HWLA armed before the injection inside the CPU copy 0", C_TB_SCOPE);

    -- INJECT [7:4] = mask (CPU copy 0), held C_INJECT_HOLD, then 0
    v_write              := (others => '0');
    v_write(7 downto 4)  := std_logic_vector(to_unsigned(cfg.inject_cpu, 4));
    jtag_write_ir(ir_value => PICOSOC_JTAG_IR_INJECT, msg => "INJECT", jtag_if => jtag_if, scope => C_TB_SCOPE, config => jtag_config(cfg, C_TAP));
    jtag_scan_dr (data_value => v_write, data_out => v_read, msg => "INJECT [7:4] = 0x" & to_hstring(v_write(7 downto 4)) & " : CPU copy 0", jtag_if => jtag_if, scope => C_TB_SCOPE, config => jtag_config(cfg, C_TAP));
    check_value  (v_read, x"0000", ERROR, "INJECT reads diff 000 in [2:0], 0 in [15:3] (before the injection)", C_TB_SCOPE);
    wait for C_INJECT_HOLD;
    jtag_scan_dr (data_value => x"0000", data_out => v_read, msg => "INJECT 0", jtag_if => jtag_if, scope => C_TB_SCOPE, config => jtag_config(cfg, C_TAP));

    -- The injection reached the CPUs : the HWLA is triggered
    read_hwla  (false, v_flags);
    check_value(v_flags(2), '1', ERROR, "HWLA triggered : the injection of INJECT [7:4] reached the CPU copy 0 (flags " & to_string(v_flags) & ")", C_TB_SCOPE);

    -- UART pads back to the user UART : the next complete line (a line may
    -- be cut by the change of the pads) is a line of the sequence, not a
    -- restart from the loop 0
    set_slv    (C_MUX_UART, clk, mux_sel);
    for i in 1 to 4 loop
      get_line(v_line, v_len, v_ok, uart_tx, cfg);
      exit when not v_ok;
      if v_len = C_LINE'length and v_line(1 to 5) = "Loop "
      then
        v_loop  := loop_number(v_line(1 to v_len));
        v_found := v_line(1 to v_len) = loop_line(v_loop);
        exit;
      end if;
    end loop;
    check_value(v_found and v_loop >= 2, ERROR, "after the injection : line " & v_line(1 to v_len) &
                " of the sequence, loop number " & integer'image(v_loop) & " >= 2 (no restart)", C_TB_SCOPE);
    check_lines(v_loop+1, C_NB_LINES, "after the injection", uart_tx, cfg);
    check_value(led0, C_SW, ERROR, "LED0 = switches 0x" & to_hstring(C_SW), C_TB_SCOPE);
    check_stable(led_diff, now - v_t0, ERROR, "led_diff stable : no reset of the user SoC by the supervisor", C_TB_SCOPE);
    check_value(led_diff, "000", ERROR, "led_diff = 000", C_TB_SCOPE);
  end procedure;

end package body tb_PicoSoC_inject_cpu_pkg;
