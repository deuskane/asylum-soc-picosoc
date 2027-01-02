//-----------------------------------------------------------------------------
// Title      : Integration test of the I2C interrupt
// Project    : Asylum
//-----------------------------------------------------------------------------
// File       : test_i2c_it.c
// Author     : mrosiere
//-----------------------------------------------------------------------------
// Description:
// Interrupt of the sbi_I2C of the user SoC, GIC source 7, with the testbench
// (scenario test_i2c_it of tb_PicoSoC : UVVM I2C BFM). The interrupt routine
// shows on LED1 the sources that it has served :
// * reset values of isr and imr, nothing in the GIC while masked
// * master : write of 1 byte to the BFM slave (end of the commands), then
//   write to an address without slave (NACK and end of the commands)
// * slave at I2C_ME, once LED0 = 1 : the BFM master writes 2 bytes, read by
//   the interrupt routine, until the end of the transfer
// * slave, once LED0 = 2 : the BFM master reads 1 byte, written by the
//   interrupt routine when the slave is addressed
// Result on the UART (test.h) : "PASS" or "FAIL <step>"
// pbcc (OpenBlaze8) saves a register at its first use : the sources are
// served in functions, so that no register of the interrupt routine is
// first used (saved) in a branch, but restored in every case ; in main, a
// bit is tested before the first polling loop, for the same reason
//-----------------------------------------------------------------------------
// Copyright (c) 2027
//-----------------------------------------------------------------------------
// Revisions  :
// Date        Version  Author   Description
// 2027-01-01  1.0      mrosiere Created
//-----------------------------------------------------------------------------

#include <stdint.h>
#include "addrmap_user.h"
#include "test.h"

//--------------------------------------
// Constant
//--------------------------------------
// Same values in tb_PicoSoC_test_i2c_it_pkg
#define UART_RX_LOOPBACK 0
#define I2C_SLAVE        0x50 // BFM slave
#define I2C_NO_SLAVE     0x51 // no slave at this address
#define I2C_ME           0x3A // slave of the SoC
#define MASTER_DATA      0xA5 // byte written by the master of the SoC
#define SLAVE_DATA0      0x3C // bytes written by the BFM master
#define SLAVE_DATA1      0xC3
#define SLAVE_DATA2      0x96 // byte read by the BFM master

// Bytes received by the slave, in the first byte of RAM2
#define RX_BYTES         PORT_RD(RAM_GLO,0)
#define RX_BYTES_CLR()   PORT_WR(RAM_GLO,0,0)
#define RX_BYTES_ADD(_DATA_) PORT_WR(RAM_GLO,0,(RX_BYTES<<1)^(_DATA_))

//--------------------------------------
// Interrupt Sub Routine
// The I2C is the only source enabled in the GIC
//--------------------------------------

// Byte written by the remote master
void i2c_rx_it(void)
{
  RX_BYTES_ADD(i2c_rd(I2C));
}

// Slave addressed : byte for the remote master, if it reads
void i2c_slave_it(void)
{
  if (i2c_status(I2C) & I2C_STATUS_SLAVE_READ_MSK)
    {
      i2c_wr(I2C,SLAVE_DATA2);
    }
}

ISR_FCT
{
  uint8_t it = gic_isr(I2C) & gic_imr(I2C);

  gpio_wr(LED1,gpio_rd(LED1)|it);

  // RX FIFO not empty is a level : read the byte, then clear the source
  if (it & I2C_IT_RX_EMPTY_B_MSK)
    {
      i2c_rx_it();
    }
  gic_clr(I2C,it);
  if (it & I2C_IT_SLAVE_MSK)
    {
      i2c_slave_it();
    }
  gic_clr(GIC,GIC_I2C_MSK);
}

//--------------------------------------
// Main
//--------------------------------------
void main()
{
  gpio_setup(LED0,OUTPUT);
  gpio_setup(LED1,OUTPUT);
  uart_setup(UART,CLOCK_FREQ,BAUD_RATE,UART_RX_LOOPBACK);
  RX_BYTES_CLR();

  // 1. Reset values : every source masked, TX FIFO empty, nothing in the GIC
  test_check(0x01,gic_imr(I2C) == 0x00);
  test_check(0x02,gic_isr(I2C) == I2C_IT_TX_EMPTY_MSK);
  test_check(0x03,(gic_isr(GIC) & GIC_I2C_MSK) == 0);

  // 2. Master write, acknowledged : end of the commands only
  //    I2C sources -> GIC source 7 -> CPU
  i2c_setup      (I2C,I2C_ME);
  gic_clr        (I2C,0xFF);
  gic_it_enable  (I2C,I2C_IT_DONE_MSK|I2C_IT_NACK_MSK);
  gic_clr        (GIC,GIC_I2C_MSK);
  gic_it_enable  (GIC,GIC_I2C_MSK);
  interrupt_setup(isr);
  interrupt_enable();
  i2c_write      (I2C,I2C_START_WRITE,I2C_ADDR_WRITE(I2C_SLAVE));
  i2c_write      (I2C,I2C_WRITE_STOP ,MASTER_DATA);
  while ((gpio_rd(LED1) & I2C_IT_DONE_MSK) == 0);
  test_check(0x04,gpio_rd(LED1) == I2C_IT_DONE_MSK);

  // 3. Master, wrong address : NACK, then end of the commands
  gpio_wr        (LED1,0);
  i2c_write      (I2C,I2C_START_WRITE_STOP,I2C_ADDR_WRITE(I2C_NO_SLAVE));
  while ((gpio_rd(LED1) & I2C_IT_DONE_MSK) == 0);
  test_check(0x05,gpio_rd(LED1) == (I2C_IT_DONE_MSK|I2C_IT_NACK_MSK));

  // 4. Slave, the BFM master writes 2 bytes : both are received when the end
  //    of the transfer comes
  gpio_wr        (LED1,0);
  gic_clr        (I2C,0xFF);
  PORT_WR        (I2C,I2C_IMR,I2C_IT_RX_EMPTY_B_MSK|I2C_IT_SLAVE_MSK|I2C_IT_SLAVE_END_MSK);
  gpio_wr        (LED0,1);
  while ((gpio_rd(LED1) & I2C_IT_SLAVE_END_MSK) == 0);
  test_check(0x06,gpio_rd(LED1) == (I2C_IT_RX_EMPTY_B_MSK|I2C_IT_SLAVE_MSK|I2C_IT_SLAVE_END_MSK));
  test_check(0x07,RX_BYTES == (((SLAVE_DATA0<<1)&0xFF)^SLAVE_DATA1));

  // 5. Slave, the BFM master reads 1 byte (checked by the testbench)
  gpio_wr        (LED1,0);
  gpio_wr        (LED0,2);
  while ((gpio_rd(LED1) & I2C_IT_SLAVE_END_MSK) == 0);
  test_check(0x08,gpio_rd(LED1) == (I2C_IT_SLAVE_MSK|I2C_IT_SLAVE_END_MSK));

  // 6. Every enabled source served : nothing left in the I2C and in the GIC
  test_check(0x09,(gic_isr(I2C) & gic_imr(I2C)) == 0);
  test_check(0x0A,(gic_isr(GIC) & GIC_I2C_MSK) == 0);

  test_pass();
}
