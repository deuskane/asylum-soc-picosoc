//-----------------------------------------------------------------------------
// Title      : Macro to define Address Map for user soc
// Project    : Asylum
//-----------------------------------------------------------------------------
// File       : addrmap_user.h
// Author     : mrosiere
//-----------------------------------------------------------------------------
// Description:
//-----------------------------------------------------------------------------
// Copyright (c) 2025
//-----------------------------------------------------------------------------
// Revisions  :
// Date        Version  Author   Description
// 2025-07-31  1.0      mrosiere Created
// 2025-11-02  1.1      mrosiere Add Timer
// 2026-05-29  1.2      mrosiere Add SPINLOCK and MAILBOX
// 2026-11-16  1.3      mrosiere Add GIC_MAILBOX0_MSK and GIC_MAILBOX1_MSK
//                               GIC_TIMER_MSK is bit 2 (0x04, was 0x03)
// 2026-11-21  1.4      mrosiere Add GIC_SWITCH_MSK
// 2026-11-21  1.5      mrosiere Add I2C
// 2026-11-21  1.6      mrosiere Add PWM
// 2027-01-01  1.7      mrosiere I2C at 0x38 (8 addresses, sbi_I2C 3.0.0)
//                               Add GIC_SPI_MSK and GIC_I2C_MSK
//-----------------------------------------------------------------------------

#ifndef _addrmap_user_h_
#define _addrmap_user_h_

//--------------------------------------
// IP
//--------------------------------------

#include "cpu.h"
#include "gpio.h"
#include "uart.h"
#include "spi.h"
#include "gic.h"
#include "timer.h"
#include "crc.h"
#include "spinlock.h"
#include "mailbox.h"
#include "i2c.h"
#include "pwm.h"

//--------------------------------------
// Address Map
//--------------------------------------
#define GIC                 0x00
#define SPINLOCK            0x02
#define SWITCH              0x04
#define LED0                0x08
#define LED1                0x0C
#define CRC                 0x10
#define MAILBOX             0x14
#define SPI                 0x18
#define UART                0x20
#define TIMER               0x28
#define PWM                 0x34
#define I2C                 0x38
#define RAM_GLO             0x40
#define RAM_LOC             0x80

//--------------------------------------
// IT
//--------------------------------------
#define GIC_IT_USER_MSK     0x01
#define GIC_UART_MSK        0x02
#define GIC_TIMER_MSK       0x04
#define GIC_MAILBOX0_MSK    0x08 // Data available in the mailbox fifo0
#define GIC_MAILBOX1_MSK    0x10 // Data available in the mailbox fifo1
#define GIC_SWITCH_MSK      0x20 // Edge on a switch (isr of the SWITCH GPIO)
#define GIC_SPI_MSK         0x40
#define GIC_I2C_MSK         0x80

#endif
