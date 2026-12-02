# 128-Point Pipelined SDF-IFFT OFDM Baseband Transmitter (Verilog RTL)

Synthesizable Verilog RTL implementation of a complete 128-subcarrier **OFDM baseband transmitter** built around a 7-stage **Radix-2 Decimation-in-Frequency (DIF) Single-Path Delay Feedback (SDF) IFFT** pipeline in Q1.15 fixed-point arithmetic.

Developed as part of undergraduate RTL hardware research on baseband architectures for **6G Joint Sensing and Communication (JCAS / ISAC)** testbeds at IIT (BHU) Varanasi.

## Architecture Overview

```mermaid
flowchart LR
    A[Payload Bits] --> B[BPSK Mapper<br/>Q1.15 ±0.5]
    B --> C[Subcarrier Mapper<br/>108 Data / 9 Pilot / 11 Null]
    C --> D[Serial-to-Parallel<br/>128 × 16-bit]
    D --> E[Gap-Free P/S<br/>Frame Control]
    E --> F[128-pt Radix-2 DIF<br/>7-Stage SDF IFFT]
    F --> G[Bit-Reversal<br/>Unscrambler]
    G --> H[Cyclic Prefix<br/>CP = 32]
    H --> I[160-Sample<br/>Time-Domain Frame]
```

### Elaborated RTL Schematic (`ofdm_tx_top`)

![OFDM TX Elaborated RTL Schematic](docs/schematic.png)

*(Full vector schematic available in [`docs/schematic.pdf`](docs/schematic.pdf).)*

## Key Specifications

| Parameter | Value |
| :--- | :--- |
| **FFT / IFFT Size ($N$)** | 128-point Radix-2 DIF SDF (7 pipelined stages) |
| **Cyclic Prefix Length (`CP_LEN`)** | 32 samples (total output frame = 160 samples) |
| **Data Format** | Signed 16-bit **Q1.15** fixed-point (`16'h4000 = +0.5`, `16'hC000 = -0.5`) |
| **Modulation** | BPSK (`1 -> +0.5`, `0 -> -0.5`, $Q = 0$) |
| **Subcarrier Allocation** | **108** data, **9** pilots (`k = 12, 24, 36, 48, 60, 68, 80, 92, 104`), **11** nulls (`k = 0, 1..5, 123..127`) |
| **Sync Preamble Mode** | Supported via `is_sync_symbol = 1` (alternating `±0.5` on data subcarriers, no payload bits consumed) |
| **IFFT Scaling** | Per-stage butterfly round-half-up divide-by-2 (`1/128` total scaling, overflow-safe) |
| **Twiddle ROM** | 64-entry Q1.15 ROM (`mem/twiddle_factors_128.mem`), conjugated on-the-fly for IFFT |
| **Flow Control** | `valid` / `ready` handshaking across BPSK, mapper, S/P, bit-reversal, and CP insertion |

## Repository Structure

```text
.
├── Makefile                    # Compile, simulate, and clean targets (Icarus Verilog)
├── README.md
├── .gitignore
├── rtl/
│   ├── ofdm_tx_top.v           # Top-level OFDM transmitter & frame-control glue
│   ├── bpsk_mapper.v           # Q1.15 BPSK bit-to-symbol mapper
│   ├── subcarrier_mapper.v     # Data/pilot/guard/DC & sync-preamble subcarrier mapper
│   ├── serial_to_parallel.v    # 128-word frame assembler with backpressure
│   ├── cp_insertion.v          # BRAM-friendly cyclic prefix prepender (32 + 128)
│   └── ifft/
│       ├── ifft_top.v          # 7-stage SDF pipeline + bit-reversal wrapper
│       ├── sdf_stage.v         # Single-Path Delay Feedback stage (delay, BF, complex mul)
│       ├── butterfly.v         # 17-bit overflow-safe Radix-2 butterfly (divide-by-2)
│       ├── delay_line.v        # Parameterized shift-register delay line
│       ├── twiddle_rom.v       # Synchronous BRAM-inferable conjugated twiddle ROM
│       └── bit_reversal.v      # 128-point bit-reversal unscrambler with valid/ready/last
├── mem/
│   └── twiddle_factors_128.mem # 64-entry Q1.15 twiddle table (0 LSB quantization error)
├── tb/
│   └── tb_ofdm_tx_manual.v     # Self-checking testbench (mapper, ideal IFFT, CP, Rx DFT)
└── docs/
    ├── schematic.pdf           # Vivado elaborated RTL schematic (vector PDF)
    └── schematic.png           # Rendered schematic preview
```

## Quick Start (Simulation)

### Prerequisites
* [Icarus Verilog (`iverilog` / `vvp`)](https://steveicarus.github.io/iverilog/) with SystemVerilog-2012 support (`-g2012`)
* *(Optional)* `gtkwave` for viewing `wave_manual.vcd`

### Run with `make`

```bash
make sim
```

### Or Compile & Run Manually

```bash
iverilog -g2012 -Wall -o tb_manual \
  tb/tb_ofdm_tx_manual.v \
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

vvp tb_manual | tee run.log
```

To test custom 108-bit payloads, edit `USER_BITS` in `tb/tb_ofdm_tx_manual.v` and re-run `make sim`.

## Verification Summary

The self-checking testbench (`tb/tb_ofdm_tx_manual.v`) drives a sync preamble (Frame 0) followed by a 108-bit data frame (Frame 1) and validates three checkpoints:

1. **Table 1 — Subcarrier Mapping:** Verifies all 128 subcarriers (108 data, 9 pilots, 11 nulls) against expected Q1.15 values (**0 mismatches**).
2. **Table 2 — Time-Domain Output & Cyclic Prefix:** Compares all 160 output samples (32 CP + 128 IFFT) against a double-precision reference IFFT (**max error ≤ 2.17 LSB** across sync, `0xA5A5...`, all-zeros, all-ones, and random payloads, well inside the 4.0 LSB tolerance) and verifies exact CP equality (**0 CP errors**).
3. **Table 3 — Receiver-Side DFT Recovery:** Performs a forward 128-point DFT on the post-CP symbol and hard-decides BPSK bits (**0 / 108 bit errors**).

## Top-Level Interface (`ofdm_tx_top`)

| Port | Dir | Width | Description |
| :--- | :---: | :---: | :--- |
| `clk` | in | 1 | System clock |
| `rst_n` | in | 1 | Active-low asynchronous reset |
| `start` | in | 1 | Start pulse to initiate a new OFDM symbol |
| `is_sync_symbol` | in | 1 | `1` = sync preamble (no payload bits read), `0` = data symbol |
| `bit_valid` / `bit_in` / `bit_ready` | in/in/out | 1/1/1 | Valid/ready payload bit stream (108 bits per data symbol) |
| `out_ready` / `out_valid` / `out_last` | in/out/out | 1/1/1 | Downstream valid/ready handshake; `out_last` marks sample 159 |
| `out_r`, `out_i` | out | 16 (signed) | Time-domain Q1.15 real and imaginary output samples |
