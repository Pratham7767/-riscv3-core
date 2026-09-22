`include "riscv_defines.vh"

// Combinational decode: splits the instruction into fields, generates the
// sign-extended immediate for whichever format applies, and produces the
// control signals the rest of the pipeline needs.
module decoder (
    input  [31:0] instr,

    output [4:0]  rs1,
    output [4:0]  rs2,
    output [4:0]  rd,
    output [2:0]  funct3,

    output reg [3:0]  alu_op,
    output reg        alu_src_imm,  // ALU operand2 = imm (else rs2)
    output reg        mem_read,
    output reg        mem_write,
    output reg        reg_write,
    output reg        mem_to_reg,   // writeback value comes from memory
    output reg        branch,
    output reg        jal,
    output reg        jalr,
    output reg        lui,
    output reg        auipc,
    output reg        illegal,
    output reg [31:0] imm
);
    wire [6:0] opcode = instr[6:0];
    wire [6:0] funct7 = instr[31:25];

    assign rs1    = instr[19:15];
    assign rs2    = instr[24:20];
    assign rd     = instr[11:7];
    assign funct3 = instr[14:12];

    wire [31:0] imm_i = {{20{instr[31]}}, instr[31:20]};
    wire [31:0] imm_s = {{20{instr[31]}}, instr[31:25], instr[11:7]};
    wire [31:0] imm_b = {{19{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0};
    wire [31:0] imm_u = {instr[31:12], 12'd0};
    wire [31:0] imm_j = {{11{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};

    always @(*) begin
        alu_op      = `ALU_ADD;
        alu_src_imm = 1'b0;
        mem_read    = 1'b0;
        mem_write   = 1'b0;
        reg_write   = 1'b0;
        mem_to_reg  = 1'b0;
        branch      = 1'b0;
        jal         = 1'b0;
        jalr        = 1'b0;
        lui         = 1'b0;
        auipc       = 1'b0;
        illegal     = 1'b0;
        imm         = 32'd0;

        case (opcode)
            `OP_RTYPE: begin
                reg_write = 1'b1;
                case ({funct7, funct3})
                    {7'b0000000, 3'b000}: alu_op = `ALU_ADD;
                    {7'b0100000, 3'b000}: alu_op = `ALU_SUB;
                    {7'b0000000, 3'b001}: alu_op = `ALU_SLL;
                    {7'b0000000, 3'b010}: alu_op = `ALU_SLT;
                    {7'b0000000, 3'b011}: alu_op = `ALU_SLTU;
                    {7'b0000000, 3'b100}: alu_op = `ALU_XOR;
                    {7'b0000000, 3'b101}: alu_op = `ALU_SRL;
                    {7'b0100000, 3'b101}: alu_op = `ALU_SRA;
                    {7'b0000000, 3'b110}: alu_op = `ALU_OR;
                    {7'b0000000, 3'b111}: alu_op = `ALU_AND;
                    default: illegal = 1'b1;
                endcase
            end

            `OP_ITYPE: begin
                reg_write   = 1'b1;
                alu_src_imm = 1'b1;
                imm         = imm_i;
                case (funct3)
                    3'b000: alu_op = `ALU_ADD;
                    3'b010: alu_op = `ALU_SLT;
                    3'b011: alu_op = `ALU_SLTU;
                    3'b100: alu_op = `ALU_XOR;
                    3'b110: alu_op = `ALU_OR;
                    3'b111: alu_op = `ALU_AND;
                    3'b001: alu_op = `ALU_SLL;
                    3'b101: alu_op = (funct7 == 7'b0100000) ? `ALU_SRA : `ALU_SRL;
                    default: illegal = 1'b1;
                endcase
            end

            `OP_LOAD: begin
                reg_write   = 1'b1;
                alu_src_imm = 1'b1;
                alu_op      = `ALU_ADD;
                mem_read    = 1'b1;
                mem_to_reg  = 1'b1;
                imm         = imm_i;
            end

            `OP_STORE: begin
                alu_src_imm = 1'b1;
                alu_op      = `ALU_ADD;
                mem_write   = 1'b1;
                imm         = imm_s;
            end

            `OP_BRANCH: begin
                branch = 1'b1;
                imm    = imm_b;
            end

            `OP_JAL: begin
                reg_write = 1'b1;
                jal       = 1'b1;
                imm       = imm_j;
            end

            `OP_JALR: begin
                reg_write   = 1'b1;
                jalr        = 1'b1;
                alu_src_imm = 1'b1;
                alu_op      = `ALU_ADD;
                imm         = imm_i;
            end

            `OP_LUI: begin
                reg_write = 1'b1;
                lui       = 1'b1;
                imm       = imm_u;
            end

            `OP_AUIPC: begin
                reg_write = 1'b1;
                auipc     = 1'b1;
                imm       = imm_u;
            end

            default: illegal = 1'b1;
        endcase
    end
endmodule
