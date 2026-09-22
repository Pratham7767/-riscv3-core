`include "riscv_defines.vh"

// Evaluates whether a branch is taken, independent of the shared ALU
// (the ALU is busy computing the store/load address style add for other
// instruction classes, so branches get their own small comparator).
module branch_unit (
    input      [31:0] rs1_val,
    input      [31:0] rs2_val,
    input      [2:0]  funct3,
    output reg        taken
);
    always @(*) begin
        case (funct3)
            `F3_BEQ : taken = (rs1_val == rs2_val);
            `F3_BNE : taken = (rs1_val != rs2_val);
            `F3_BLT : taken = ($signed(rs1_val) <  $signed(rs2_val));
            `F3_BGE : taken = ($signed(rs1_val) >= $signed(rs2_val));
            `F3_BLTU: taken = (rs1_val <  rs2_val);
            `F3_BGEU: taken = (rs1_val >= rs2_val);
            default : taken = 1'b0;
        endcase
    end
endmodule
