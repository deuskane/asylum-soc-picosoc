-------------------------------------------------------------------------------
-- Title      : tb_PicoSoC_test_i2c_it_pkg
-- Project    : PicoSoC
-------------------------------------------------------------------------------
-- File       : tb_PicoSoC_test_i2c_it_pkg.vhd
-- Author     : Mathieu Rosiere
-------------------------------------------------------------------------------
-- Description: Scenario test_i2c_it of tb_PicoSoC, from reset (firmware
--              esw/test/test_i2c_it.c, I2C served by interrupt) with the UVVM
--              I2C BFM :
--              * BFM slave at C_SLAVE : write of C_MASTER_DATA by the SoC
--              * BFM master, once LED0 = 1 : write of C_SLAVE_WRITE to the
--                slave of the SoC at C_ME
--              * BFM master, once LED0 = 2 : read of C_SLAVE_READ, sent by
--                the interrupt routine
--              * result line "PASS" : sources checked by the firmware
-------------------------------------------------------------------------------
-- Copyright (c) 2027
-------------------------------------------------------------------------------
-- Revisions  :
-- Date        Version  Author   Description
-- 2027-01-01  1.0      mrosiere Created
-------------------------------------------------------------------------------

library ieee;
use     ieee.std_logic_1164.all;
use     ieee.numeric_std.all;

library uvvm_util;
context uvvm_util.uvvm_util_context;

library bitvis_vip_i2c;
use     bitvis_vip_i2c.i2c_bfm_pkg.all;

library work;
use     work.tb_PicoSoC_bfm_pkg.all;
use     work.tb_PicoSoC_test_i2c_pkg.bfm_config;
use     work.tb_PicoSoC_test_i2c_pkg.C_ME;

package tb_PicoSoC_test_i2c_it_pkg is

  -- Transfers between the I2C of the SoC and the BFM
  procedure run
    (constant cfg      : in    t_tb_cfg
    ;signal   led0     : in    std_logic_vector
    ;signal   i2c_if   : inout t_i2c_if
    ;signal   uart_tx  : in    std_logic
    );

end package tb_PicoSoC_test_i2c_it_pkg;

package body tb_PicoSoC_test_i2c_it_pkg is

  procedure run
    (constant cfg      : in    t_tb_cfg
    ;signal   led0     : in    std_logic_vector
    ;signal   i2c_if   : inout t_i2c_if
    ;signal   uart_tx  : in    std_logic
    ) is
    -- Constants of esw/test/test_i2c_it.c
    constant C_MASTER_DATA : t_byte_array     := (0 => x"A5");    -- MASTER_DATA
    constant C_SLAVE_WRITE : t_byte_array     := (x"3C", x"C3");  -- SLAVE_DATA0 / 1
    constant C_SLAVE_READ  : t_byte_array     := (0 => x"96");    -- SLAVE_DATA2
    constant C_CONFIG      : t_i2c_bfm_config := bfm_config(cfg);
  begin
    log(ID_SEQUENCER, "test_i2c_it : I2C served by interrupt, UVVM I2C BFM", C_TB_SCOPE);

    i2c_slave_check    (C_MASTER_DATA, "SoC master write : address + W and byte", i2c_if, C_WRITE_BIT, ERROR, C_TB_SCOPE, shared_msg_id_panel, C_CONFIG);

    wait_value(led0, x"01", cfg, "LED0 = 1 : slave of the SoC ready for a write");
    i2c_master_transmit(to_unsigned(C_ME, 7), C_SLAVE_WRITE, "SoC slave : write of the BFM master", i2c_if, RELEASE_LINE_AFTER_TRANSFER,        C_TB_SCOPE, shared_msg_id_panel, C_CONFIG);

    wait_value(led0, x"02", cfg, "LED0 = 2 : slave of the SoC ready for a read");
    i2c_master_check   (to_unsigned(C_ME, 7), C_SLAVE_READ , "SoC slave : read of the BFM master" , i2c_if, RELEASE_LINE_AFTER_TRANSFER, ERROR, C_TB_SCOPE, shared_msg_id_panel, C_CONFIG);

    wait_pass("test_i2c_it", uart_tx, cfg);
  end procedure;

end package body tb_PicoSoC_test_i2c_it_pkg;
