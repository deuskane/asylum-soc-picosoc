#-----------------------------------------------------------------------------
# Title      : Variables of the syn_* targets of PicoSoC
# Project    : Asylum
#-----------------------------------------------------------------------------
# File       : yosys_synth.mk
# Author     : mrosiere
#-----------------------------------------------------------------------------
# Description: Copied in the work directory of the syn_* targets as
#              yosys_synth_ip.mk (fileset syn_yosys), included by
#              yosys_synth.mk of asylum:utils:yosys_synth.
#-----------------------------------------------------------------------------
# Copyright (c) 2026
#-----------------------------------------------------------------------------
# Revisions  :
# Date        Version  Author   Description
# 2026-12-22  1.0      mrosiere Created
#-----------------------------------------------------------------------------

# The registers of PicoSoC_top are on clk, clk_i divided by FSYS / FSYS_INT
# (soc4 with the NG-MEDIUM generics : by 2) : the maximum frequency of the
# syn_* targets is the one of this internal clock. Without division (soc1 :
# clk is clk_i), it is the one of clk_i.
SYN_CLOCK_INT = clk
