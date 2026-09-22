# riscv3-core

A 3-stage, in-order RV32I pipeline written from scratch in Verilog, with a
self-checking [cocotb](https://www.cocotb.org/) testbench.

```
        Stage 1 (IF_ID)        Stage 2 (EX)              Stage 3 (WB)
      ┌───────────────────┐  ┌────────────────────┐  ┌────────────────────┐
      │ PC → instr. fetch  │  │ forwarding mux      │  │ data memory access │
      │ decode             │→ │ ALU / branch / jump  │→ │ load alignment      │
      │ register file read │  │ resolution           │  │ register writeback │
      └───────────────────┘  └────────────────────┘  └────────────────────┘
```

## Why 3 stages

Fetch and Decode share a single stage here, so an instruction reads its
operands the same cycle it's decoded. That collapses the usual 5-stage
hazard story down to two cheap mechanisms instead of a full
forwarding/stall unit:

1. **One forwarding mux at the EX-stage ALU inputs**, sourced from
   whichever instruction is currently in WB. This alone covers every
   back-to-back RAW hazard between ALU ops.
2. **A write-first bypass inside the register file** (`regfile.v`):
   if this cycle's write address matches a read address, the read port
   returns the value being written instead of the stale stored value.
   This covers the two-cycle-apart hazard for free.

Because data memory is modeled with a combinational (asynchronous) read,
even the classic **load-use hazard** is resolved by the same single
forwarding mux — no pipeline stall is needed for data hazards at all.
The only thing that costs a cycle is a **taken branch or jump**: since
it resolves in EX, one wrong-path instruction has already been fetched
speculatively, so it gets flushed (bubbled) and the PC redirects.

## Instruction set support

Full RV32I base integer ISA except `FENCE`, `ECALL`, `EBREAK`, and CSR
instructions:

- R-type: `ADD SUB AND OR XOR SLT SLTU SLL SRL SRA`
- I-type: `ADDI ANDI ORI XORI SLTI SLTIU SLLI SRLI SRAI`
- Loads/stores (byte/half/word, signed + unsigned): `LB LH LW LBU LHU SB SH SW`
- Branches: `BEQ BNE BLT BGE BLTU BGEU`
- Jumps: `JAL JALR`
- Upper-immediate: `LUI AUIPC`
- Illegal opcodes/funct combinations are flagged on `dbg_illegal` rather
  than silently executed.

## Repo layout

```
rtl/     synthesizable core (alu, regfile, decoder, branch_unit, riscv3_core)
sim/     simulation-only memories + top-level wrapper (soc_top)
tb/      cocotb testbench + Makefile + a small Python RV32I encoder
docs/    (add your own block diagrams / waveform screenshots here)
```

`riscv3_core.v` is the only file you'd instantiate in a larger SoC — it
exposes plain `imem`/`dmem` read/write ports so you can swap the
behavioral memories in `sim/` for real SRAM or a bus interface later.

## Running the tests

```bash
# one-time setup
sudo apt install iverilog gtkwave
pip install cocotb

cd tb
make
```

Expected output: 5 test groups, all passing:

```
test_alu_and_forwarding                    PASS
test_shifts_and_immediates                 PASS
test_store_load_and_load_use_forwarding    PASS
test_branch_taken_and_not_taken            PASS
test_jal_and_jalr                          PASS
```

Each test hand-encodes a short RV32I program in Python (`riscv_asm.py`),
pokes it directly into the instruction memory, runs the core, then
checks the register file / data memory contents against expected
values — e.g. `test_store_load_and_load_use_forwarding` deliberately
uses a loaded value in the very next instruction to exercise the
load-use forwarding path described above.

Every run writes `tb/waves.vcd` automatically — open it with
`gtkwave tb/waves.vcd`.

## Notes / possible extensions

- No stall/hazard-detection unit is needed for data hazards in this
  3-stage arrangement (see above) — that trade-off is itself worth
  being able to explain, since most RISC-V course projects use a
  5-stage pipeline where a load-use stall is unavoidable.
- Branches/jumps always cost a 1-cycle bubble; a next step would be
  early branch resolution (computing simple branches in stage 1) to
  remove that penalty for the common case.
- Exceptions are detected (`dbg_illegal`) but not yet trapped —
  there's no CSR file or trap vector.
