# Makefile for 128-Point Pipelined SDF-IFFT OFDM Transmitter

IVERILOG ?= iverilog
VVP      ?= vvp
GTKWAVE  ?= gtkwave

SIM_BIN  := build/tb_manual
LOG_FILE := build/run.log
VCD_FILE := wave_manual.vcd

RTL_SRCS := \
	rtl/ofdm_tx_top.v \
	rtl/bpsk_mapper.v \
	rtl/subcarrier_mapper.v \
	rtl/serial_to_parallel.v \
	rtl/cp_insertion.v \
	rtl/ifft/ifft_top.v \
	rtl/ifft/sdf_stage.v \
	rtl/ifft/butterfly.v \
	rtl/ifft/delay_line.v \
	rtl/ifft/twiddle_rom.v \
	rtl/ifft/bit_reversal.v

TB_SRCS  := tb/tb_ofdm_tx_manual.v

.PHONY: all compile sim wave clean

all: sim

compile:
	@mkdir -p build
	$(IVERILOG) -g2012 -Wall -o $(SIM_BIN) $(TB_SRCS) $(RTL_SRCS)

sim: compile
	$(VVP) $(SIM_BIN) | tee $(LOG_FILE)

wave: sim
	$(GTKWAVE) $(VCD_FILE) &

clean:
	rm -rf build $(VCD_FILE) input_bits.txt output_samples.txt
