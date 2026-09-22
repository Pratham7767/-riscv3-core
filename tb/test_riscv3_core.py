"""
Self-checking cocotb testbench for riscv3_core.

Each test builds a small directed program in Python (see riscv_asm.py),
pokes it directly into the instruction-memory array inside the DUT,
runs the core for enough cycles to retire it, then checks the register
file / data memory contents against hand-computed expected values.
"""

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge

from riscv_asm import (
    ADD, SUB, AND, OR, XOR, SLT, SLTU, SLL, SRL, SRA,
    ADDI, ANDI, ORI, XORI, SLTI, SLTIU,
    LB, LH, LW, LBU, LHU, SB, SH, SW,
    BEQ, BNE, BLT, BGE, BLTU, BGEU,
    JAL, JALR, LUI, AUIPC, NOP,
)

MASK32 = 0xFFFFFFFF


def s32(x):
    """Wrap a Python int into an unsigned 32-bit value (two's complement)."""
    return x & MASK32


async def start_clock(dut):
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())


async def load_program(dut, words):
    for i, w in enumerate(words):
        dut.u_imem.mem[i].value = s32(w)


async def reset_dut(dut):
    dut.reset.value = 1
    await RisingEdge(dut.clk)
    await RisingEdge(dut.clk)
    dut.reset.value = 0


def reg(dut, n):
    """Read architectural register xN (n must be 1..31)."""
    assert 1 <= n <= 31
    return int(dut.u_core.u_regfile.regs[n].value) & MASK32


def dmem_word(dut, byte_addr):
    word_addr = (byte_addr >> 2) << 2
    b0 = int(dut.u_dmem.mem[word_addr].value)
    b1 = int(dut.u_dmem.mem[word_addr + 1].value)
    b2 = int(dut.u_dmem.mem[word_addr + 2].value)
    b3 = int(dut.u_dmem.mem[word_addr + 3].value)
    return (b3 << 24) | (b2 << 16) | (b1 << 8) | b0


async def run_program(dut, words, cycles=None):
    await start_clock(dut)
    await reset_dut(dut)
    await load_program(dut, words)
    n = cycles if cycles is not None else (len(words) + 8)
    for _ in range(n):
        await RisingEdge(dut.clk)


@cocotb.test()
async def test_alu_and_forwarding(dut):
    """R-type ALU ops, including back-to-back and 2-apart RAW hazards."""
    prog = [
        ADDI(1, 0, 5),     # x1 = 5
        ADDI(2, 0, 7),     # x2 = 7
        ADD(3, 1, 2),      # x3 = x1(2-back) + x2(back-to-back) = 12
        SUB(4, 3, 1),      # x4 = x3(back-to-back) - x1 = 7
        AND(5, 3, 2),      # x5 = 12 & 7 = 4
        OR(6, 3, 2),       # x6 = 12 | 7 = 15
        XOR(7, 3, 2),      # x7 = 12 ^ 7 = 11
        SLT(8, 1, 2),      # x8 = (5 < 7) = 1
        SLTU(9, 2, 1),     # x9 = (7 <u 5) = 0
    ]
    await run_program(dut, prog)

    assert reg(dut, 3) == 12
    assert reg(dut, 4) == 7
    assert reg(dut, 5) == 4
    assert reg(dut, 6) == 15
    assert reg(dut, 7) == 11
    assert reg(dut, 8) == 1
    assert reg(dut, 9) == 0


@cocotb.test()
async def test_shifts_and_immediates(dut):
    """Shift ops and the I-type immediate variants."""
    prog = [
        ADDI(1, 0, 1),       # x1 = 1
        SLL(2, 1, 1),        # placeholder, overwritten below (shamt from reg)
        ADDI(3, 0, 4),       # x3 = 4 (shift amount)
        SLL(4, 1, 3),        # x4 = 1 << 4 = 16
        ADDI(5, 0, -8),      # x5 = -8
        SRA(6, 5, 3),        # x6 = -8 >>> 4 = -1 (arithmetic)
        SRL(7, 5, 3),        # x7 = (-8 as unsigned) >> 4
        ANDI(8, 5, 0x0F),    # x8 = (-8) & 0xF = 8
        ORI(9, 1, 0x10),     # x9 = 1 | 0x10 = 0x11
        XORI(10, 1, 0xFF),   # x10 = 1 ^ 0xFF = 0xFE
        SLTI(11, 1, 2),      # x11 = (1 < 2) = 1
        SLTIU(12, 1, 2),     # x12 = (1 <u 2) = 1
        LUI(13, 0x12345000), # x13 = 0x12345000
        AUIPC(14, 0x1000),   # x14 = pc(=13*4=52=0x34) + 0x1000
    ]
    await run_program(dut, prog)

    assert reg(dut, 4) == 16
    assert reg(dut, 6) == s32(-1)
    assert reg(dut, 7) == (s32(-8) >> 4)
    assert reg(dut, 8) == 8
    assert reg(dut, 9) == 0x11
    assert reg(dut, 10) == 0xFE
    assert reg(dut, 11) == 1
    assert reg(dut, 12) == 1
    assert reg(dut, 13) == 0x12345000
    assert reg(dut, 14) == s32(13 * 4 + 0x1000)


@cocotb.test()
async def test_store_load_and_load_use_forwarding(dut):
    """Store/load of all widths, plus using a loaded value the very next
    instruction (the case that would need a stall in a deeper pipeline --
    here it must resolve for free through the single EX-stage forward)."""
    prog = [
        ADDI(1, 0, 100),   # x1 = 100
        ADDI(2, 0, 0),     # x2 = base address 0
        SW(1, 2, 0),       # mem[0] = 100
        LW(3, 2, 0),       # x3 = mem[0] = 100
        ADDI(4, 3, 1),     # load-use: x4 = x3 + 1 = 101 (no bubble in source)
        SB(1, 2, 4),       # mem[4] = 100 (byte)
        LBU(5, 2, 4),      # x5 = 100 (zero-extended)
        LB(6, 2, 4),       # x6 = 100 (sign-extended, still positive)
        ADDI(7, 0, -5),    # x7 = -5
        SW(7, 2, 8),       # mem[8] = 0xFFFFFFFB
        LH(8, 2, 8),       # x8 = sign-extended low halfword = -5
        LHU(9, 2, 8),      # x9 = zero-extended low halfword = 0xFFFB
    ]
    await run_program(dut, prog)

    assert reg(dut, 3) == 100
    assert reg(dut, 4) == 101
    assert reg(dut, 5) == 100
    assert reg(dut, 6) == 100
    assert reg(dut, 8) == s32(-5)
    assert reg(dut, 9) == 0xFFFB
    assert dmem_word(dut, 0) == 100


@cocotb.test()
async def test_branch_taken_and_not_taken(dut):
    """BEQ taken must skip the next instruction; BNE not-taken must fall
    through -- checked via marker registers that only get written on the
    correct path."""
    prog = [
        ADDI(1, 0, 10),          # x1 = 10
        ADDI(2, 0, 10),          # x2 = 10  (equal)
        BEQ(1, 2, 4 * 2),        # idx2: taken -> skip idx3, land at idx4
        ADDI(20, 0, 999),        # idx3: must NOT execute
        ADDI(21, 0, 111),        # idx4: marker for "branch taken correctly"
        BNE(1, 2, 4 * 3),        # idx5: not taken (equal) -> falls through
        ADDI(22, 0, 222),        # idx6: must execute (fallthrough)
        ADDI(23, 0, 999),        # idx7: would be the (wrong) branch target
    ]
    await run_program(dut, prog)

    assert reg(dut, 20) == 0        # never written
    assert reg(dut, 21) == 111
    assert reg(dut, 22) == 222


@cocotb.test()
async def test_jal_and_jalr(dut):
    """JAL must skip the fallthrough instruction and link PC+4; JALR must
    jump to a register-computed target."""
    prog = [
        JAL(30, 4 * 2),           # idx0: jump to idx2, x30 = link = 4
        ADDI(31, 0, 999),         # idx1: must NOT execute
        ADDI(1, 0, 111),          # idx2: landed here, marker
        AUIPC(2, 0),              # idx3: x2 = pc = 12 (0xC)
        JALR(3, 2, 4 * 3),        # idx4: target = x2 + 12 = 24 -> idx6
        ADDI(4, 0, 999),          # idx5: must NOT execute
        ADDI(5, 0, 222),          # idx6: landing marker
    ]
    await run_program(dut, prog)

    assert reg(dut, 30) == 4      # link value from JAL = pc(0) + 4
    assert reg(dut, 31) == 0      # never executed
    assert reg(dut, 1) == 111
    assert reg(dut, 2) == 12      # AUIPC captured its own PC
    assert reg(dut, 3) == 20      # JALR link = PC(16) + 4
    assert reg(dut, 4) == 0       # never executed
    assert reg(dut, 5) == 222
