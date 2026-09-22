"""
Minimal RV32I instruction encoder.

Not a general assembler -- just enough to hand-encode small directed test
programs in Python for the cocotb testbench, without needing an external
RISC-V toolchain. Each function returns a 32-bit instruction word (int).
"""

def _r(bits, n):
    return bits & ((1 << n) - 1)


def r_type(funct7, rs2, rs1, funct3, rd, opcode):
    return (_r(funct7, 7) << 25) | (_r(rs2, 5) << 20) | (_r(rs1, 5) << 15) \
        | (_r(funct3, 3) << 12) | (_r(rd, 5) << 7) | _r(opcode, 7)


def i_type(imm, rs1, funct3, rd, opcode):
    return (_r(imm, 12) << 20) | (_r(rs1, 5) << 15) | (_r(funct3, 3) << 12) \
        | (_r(rd, 5) << 7) | _r(opcode, 7)


def s_type(imm, rs2, rs1, funct3, opcode):
    imm11_5 = (imm >> 5) & 0x7F
    imm4_0 = imm & 0x1F
    return (_r(imm11_5, 7) << 25) | (_r(rs2, 5) << 20) | (_r(rs1, 5) << 15) \
        | (_r(funct3, 3) << 12) | (_r(imm4_0, 5) << 7) | _r(opcode, 7)


def b_type(imm, rs2, rs1, funct3, opcode):
    # imm is a signed byte offset, must be even
    imm12 = (imm >> 12) & 0x1
    imm10_5 = (imm >> 5) & 0x3F
    imm4_1 = (imm >> 1) & 0xF
    imm11 = (imm >> 11) & 0x1
    return (_r(imm12, 1) << 31) | (_r(imm10_5, 6) << 25) | (_r(rs2, 5) << 20) \
        | (_r(rs1, 5) << 15) | (_r(funct3, 3) << 12) | (_r(imm4_1, 4) << 8) \
        | (_r(imm11, 1) << 7) | _r(opcode, 7)


def u_type(imm, rd, opcode):
    return (_r(imm >> 12, 20) << 12) | (_r(rd, 5) << 7) | _r(opcode, 7)


def j_type(imm, rd, opcode):
    imm20 = (imm >> 20) & 0x1
    imm10_1 = (imm >> 1) & 0x3FF
    imm11 = (imm >> 11) & 0x1
    imm19_12 = (imm >> 12) & 0xFF
    return (_r(imm20, 1) << 31) | (_r(imm10_1, 10) << 21) | (_r(imm11, 1) << 20) \
        | (_r(imm19_12, 8) << 12) | (_r(rd, 5) << 7) | _r(opcode, 7)


OP_RTYPE, OP_ITYPE, OP_LOAD, OP_STORE = 0b0110011, 0b0010011, 0b0000011, 0b0100011
OP_BRANCH, OP_JAL, OP_JALR = 0b1100011, 0b1101111, 0b1100111
OP_LUI, OP_AUIPC = 0b0110111, 0b0010111


def ADD(rd, rs1, rs2):  return r_type(0b0000000, rs2, rs1, 0b000, rd, OP_RTYPE)
def SUB(rd, rs1, rs2):  return r_type(0b0100000, rs2, rs1, 0b000, rd, OP_RTYPE)
def AND(rd, rs1, rs2):  return r_type(0b0000000, rs2, rs1, 0b111, rd, OP_RTYPE)
def OR(rd, rs1, rs2):   return r_type(0b0000000, rs2, rs1, 0b110, rd, OP_RTYPE)
def XOR(rd, rs1, rs2):  return r_type(0b0000000, rs2, rs1, 0b100, rd, OP_RTYPE)
def SLT(rd, rs1, rs2):  return r_type(0b0000000, rs2, rs1, 0b010, rd, OP_RTYPE)
def SLTU(rd, rs1, rs2): return r_type(0b0000000, rs2, rs1, 0b011, rd, OP_RTYPE)
def SLL(rd, rs1, rs2):  return r_type(0b0000000, rs2, rs1, 0b001, rd, OP_RTYPE)
def SRL(rd, rs1, rs2):  return r_type(0b0000000, rs2, rs1, 0b101, rd, OP_RTYPE)
def SRA(rd, rs1, rs2):  return r_type(0b0100000, rs2, rs1, 0b101, rd, OP_RTYPE)

def ADDI(rd, rs1, imm):  return i_type(imm, rs1, 0b000, rd, OP_ITYPE)
def ANDI(rd, rs1, imm):  return i_type(imm, rs1, 0b111, rd, OP_ITYPE)
def ORI(rd, rs1, imm):   return i_type(imm, rs1, 0b110, rd, OP_ITYPE)
def XORI(rd, rs1, imm):  return i_type(imm, rs1, 0b100, rd, OP_ITYPE)
def SLTI(rd, rs1, imm):  return i_type(imm, rs1, 0b010, rd, OP_ITYPE)
def SLTIU(rd, rs1, imm): return i_type(imm, rs1, 0b011, rd, OP_ITYPE)

def LB(rd, rs1, imm):  return i_type(imm, rs1, 0b000, rd, OP_LOAD)
def LH(rd, rs1, imm):  return i_type(imm, rs1, 0b001, rd, OP_LOAD)
def LW(rd, rs1, imm):  return i_type(imm, rs1, 0b010, rd, OP_LOAD)
def LBU(rd, rs1, imm): return i_type(imm, rs1, 0b100, rd, OP_LOAD)
def LHU(rd, rs1, imm): return i_type(imm, rs1, 0b101, rd, OP_LOAD)

def SB(rs2, rs1, imm): return s_type(imm, rs2, rs1, 0b000, OP_STORE)
def SH(rs2, rs1, imm): return s_type(imm, rs2, rs1, 0b001, OP_STORE)
def SW(rs2, rs1, imm): return s_type(imm, rs2, rs1, 0b010, OP_STORE)

def BEQ(rs1, rs2, imm):  return b_type(imm, rs2, rs1, 0b000, OP_BRANCH)
def BNE(rs1, rs2, imm):  return b_type(imm, rs2, rs1, 0b001, OP_BRANCH)
def BLT(rs1, rs2, imm):  return b_type(imm, rs2, rs1, 0b100, OP_BRANCH)
def BGE(rs1, rs2, imm):  return b_type(imm, rs2, rs1, 0b101, OP_BRANCH)
def BLTU(rs1, rs2, imm): return b_type(imm, rs2, rs1, 0b110, OP_BRANCH)
def BGEU(rs1, rs2, imm): return b_type(imm, rs2, rs1, 0b111, OP_BRANCH)

def JAL(rd, imm):       return j_type(imm, rd, OP_JAL)
def JALR(rd, rs1, imm): return i_type(imm, rs1, 0b000, rd, OP_JALR)

def LUI(rd, imm):   return u_type(imm, rd, OP_LUI)
def AUIPC(rd, imm): return u_type(imm, rd, OP_AUIPC)

def NOP(): return ADDI(0, 0, 0)
