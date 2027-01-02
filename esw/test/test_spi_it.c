//-----------------------------------------------------------------------------
// Title      : Integration test of the SPI interrupt
// Project    : Asylum
//-----------------------------------------------------------------------------
// File       : test_spi_it.c
// Author     : mrosiere
//-----------------------------------------------------------------------------
// Description:
// Interrupt of the sbi_spi of the user SoC, GIC source 6, with the SPI flash
// of the testbench (scenario test_spi_it of tb_PicoSoC, flash model m25p40
// preloaded with sim/mem/memory.mem : 01 02 03 04 at address 0) :
// * reset values of isr and imr
// * source masked in the SPI : recorded in isr, nothing in the GIC
// * read of 4 bytes by interrupt : the interrupt routine reads each byte
//   (RX FIFO not empty) and counts the end of the transaction on LED1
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
#define UART_RX_LOOPBACK 0
#define NB_BYTES         4
#define LED0_BYTES       0x6C // bits 1:0 of the bytes 01 02 03 04, the first one in bits 7:6

//--------------------------------------
// Interrupt Sub Routine
// The SPI is the only source enabled in the GIC
//--------------------------------------

// One more byte on LED0
void spi_rx_it(void)
{
  gpio_wr(LED0,(gpio_rd(LED0)<<2) | (spi_rx(SPI) & 0x03));
}

// One more transaction on LED1
void spi_done_it(void)
{
  gpio_wr(LED1,gpio_rd(LED1)+1);
}

ISR_FCT
{
  uint8_t it = gic_isr(SPI) & gic_imr(SPI);

  // RX FIFO not empty is a level : read the byte, then clear the source
  if (it & SPI_IT_RX_EMPTY_B_MSK)
    {
      spi_rx_it();
    }
  gic_clr(SPI,it);
  if (it & SPI_IT_DONE_MSK)
    {
      spi_done_it();
    }
  gic_clr(GIC,GIC_SPI_MSK);
}

//--------------------------------------
// Main
//--------------------------------------
void main()
{
  gpio_setup(LED0,OUTPUT);
  gpio_setup(LED1,OUTPUT);
  uart_setup(UART,CLOCK_FREQ,BAUD_RATE,UART_RX_LOOPBACK);

  // 1. Reset values : every source masked, TX FIFO empty, nothing in the GIC
  test_check(0x01,gic_imr(SPI) == 0x00);
  test_check(0x02,gic_isr(SPI) == SPI_IT_TX_EMPTY_MSK);
  test_check(0x03,(gic_isr(GIC) & GIC_SPI_MSK) == 0);

  // 2. Instruction alone, sources masked in the SPI : the end of the
  //    transaction is recorded in isr, the GIC sees nothing
  PORT_WR  (SPI,SPI_PRESCALER,0x01);
  spi_setup(SPI,0,0,SPI_LOOPBACK_DISABLE);
  spi_inst (SPI,SPI_WRITE_ENABLE,SPI_LAST);
  while ((gic_isr(SPI) & SPI_IT_DONE_MSK) == 0);
  test_check(0x04,(gic_isr(GIC) & GIC_SPI_MSK) == 0);

  // 3. Read by interrupt : SPI sources "RX FIFO not empty" and "end of the
  //    transaction" -> GIC source 6 -> CPU
  gic_clr        (SPI,0xFF);
  gic_it_enable  (SPI,SPI_IT_RX_EMPTY_B_MSK|SPI_IT_DONE_MSK);
  gic_clr        (GIC,GIC_SPI_MSK);
  gic_it_enable  (GIC,GIC_SPI_MSK);
  interrupt_setup(isr);
  interrupt_enable();
  spi_inst24     (SPI,SPI_SINGLE_READ,0x000000,SPI_CONTINUE);
  spi_cmd        (SPI,SPI_TX_DISABLE,SPI_RX_ENABLE,SPI_LAST,SPI_CMD_SIZE_SINGLE,NB_BYTES-1);
  while (gpio_rd(LED1) == 0);
  test_check(0x05,gpio_rd(LED0) == LED0_BYTES);
  test_check(0x06,gpio_rd(LED1) == 1);

  // 4. Every enabled source served : nothing left in the SPI and in the GIC
  test_check(0x07,(gic_isr(SPI) & gic_imr(SPI)) == 0);
  test_check(0x08,(gic_isr(GIC) & GIC_SPI_MSK) == 0);

  test_pass();
}
