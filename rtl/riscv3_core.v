`include "riscv_defines.vh"

// ---------------------------------------------------------------------
// riscv3_core: a 3-stage in-order RV32I pipeline.
//
//   Stage 1 (IF_ID): PC generation, instruction fetch, decode, register
//                     file read.
//   Stage 2 (EX)    : forwarding mux, ALU / branch / jump resolution.
//   Stage 3 (WB)    : data memory access, load alignment, register
//                     writeback.
//
// Because Fetch and Decode share one stage (register operands are read
// the same cycle they're decoded), the only data hazard that needs a
// forwarding path is "the instruction immediately ahead of me is about
// to write the register I need" -- handled by a single forwarding mux
// at the EX-stage ALU inputs, sourced from the instruction currently in
// WB. The two-cycle-apart hazard (WB writing the same cycle a later
// instruction reads that register in stage 1) is resolved for free by
// the write-first bypass inside regfile.v. Because data memory here is
// modeled with a combinational (asynchronous) read, even the classic
// load-use hazard is covered by that same single forwarding path --
// no pipeline stall is needed for data hazards.
//
// Control hazards (taken branches, JAL, JALR) are resolved in the EX
// stage, one cycle after the next instruction has already been
// speculatively fetched. When that happens the core redirects the PC
// and squashes (bubbles) the instruction sitting in the ID/EX register,
// costing a single-cycle penalty.
// ---------------------------------------------------------------------

module riscv3_core #(
    parameter [31:0] RESET_PC = 32'h0000_0000
) (
    input             clk,
    input             reset,

    // Instruction memory interface (combinational read)
    output     [31:0] imem_addr,
    input      [31:0] imem_rdata,

    // Data memory interface (combinational read, byte-strobed write)
    output     [31:0] dmem_addr,
    output            dmem_read,
    output            dmem_write,
    output     [3:0]  dmem_wstrb,
    output     [31:0] dmem_wdata,
    input      [31:0] dmem_rdata,

    // Debug / observability (handy for the testbench, harmless in synthesis)
    output     [31:0] dbg_pc,
    output            dbg_illegal
);

    // =====================================================================
    // Stage 1: IF / ID
    // =====================================================================
    reg  [31:0] pc;
    wire [31:0] pc_plus4 = pc + 32'd4;

    assign imem_addr = pc;
    wire [31:0] instr = imem_rdata;

    wire [4:0]  d_rs1, d_rs2, d_rd;
    wire [2:0]  d_funct3;
    wire [3:0]  d_alu_op;
    wire        d_alu_src_imm, d_mem_read, d_mem_write, d_reg_write,
                d_mem_to_reg, d_branch, d_jal, d_jalr, d_lui, d_auipc,
                d_illegal;
    wire [31:0] d_imm;

    decoder u_decoder (
        .instr       (instr),
        .rs1         (d_rs1),
        .rs2         (d_rs2),
        .rd          (d_rd),
        .funct3      (d_funct3),
        .alu_op      (d_alu_op),
        .alu_src_imm (d_alu_src_imm),
        .mem_read    (d_mem_read),
        .mem_write   (d_mem_write),
        .reg_write   (d_reg_write),
        .mem_to_reg  (d_mem_to_reg),
        .branch      (d_branch),
        .jal         (d_jal),
        .jalr        (d_jalr),
        .lui         (d_lui),
        .auipc       (d_auipc),
        .illegal     (d_illegal),
        .imm         (d_imm)
    );

    // Regfile write port comes from stage 3; declared up front so the
    // write-first bypass inside regfile.v can service stage-1 reads.
    wire        wb_reg_write;
    wire [4:0]  wb_rd_addr;
    wire [31:0] wb_write_data;

    wire [31:0] rf_rs1_data, rf_rs2_data;

    regfile u_regfile (
        .clk      (clk),
        .reset    (reset),
        .we       (wb_reg_write),
        .rd_addr  (wb_rd_addr),
        .rd_data  (wb_write_data),
        .rs1_addr (d_rs1),
        .rs2_addr (d_rs2),
        .rs1_data (rf_rs1_data),
        .rs2_data (rf_rs2_data)
    );

    // ---- ID/EX pipeline register ----
    reg  [31:0] id_ex_pc, id_ex_pc_plus4;
    reg  [4:0]  id_ex_rs1_addr, id_ex_rs2_addr, id_ex_rd_addr;
    reg  [31:0] id_ex_rs1_data, id_ex_rs2_data, id_ex_imm;
    reg  [2:0]  id_ex_funct3;
    reg  [3:0]  id_ex_alu_op;
    reg         id_ex_alu_src_imm, id_ex_mem_read, id_ex_mem_write,
                id_ex_reg_write, id_ex_mem_to_reg, id_ex_branch,
                id_ex_jal, id_ex_jalr, id_ex_lui, id_ex_auipc,
                id_ex_illegal;

    wire        flush;   // driven by EX-stage redirect, declared below

    always @(posedge clk) begin
        if (reset || flush) begin
            id_ex_reg_write   <= 1'b0;
            id_ex_mem_read    <= 1'b0;
            id_ex_mem_write   <= 1'b0;
            id_ex_branch      <= 1'b0;
            id_ex_jal         <= 1'b0;
            id_ex_jalr        <= 1'b0;
            id_ex_lui         <= 1'b0;
            id_ex_auipc       <= 1'b0;
            id_ex_illegal     <= 1'b0;
            id_ex_rd_addr     <= 5'd0;
            id_ex_rs1_addr    <= 5'd0;
            id_ex_rs2_addr    <= 5'd0;
        end else begin
            id_ex_reg_write   <= d_reg_write;
            id_ex_mem_read    <= d_mem_read;
            id_ex_mem_write   <= d_mem_write;
            id_ex_branch      <= d_branch;
            id_ex_jal         <= d_jal;
            id_ex_jalr        <= d_jalr;
            id_ex_lui         <= d_lui;
            id_ex_auipc       <= d_auipc;
            id_ex_illegal     <= d_illegal;
            id_ex_rd_addr     <= d_rd;
            id_ex_rs1_addr    <= d_rs1;
            id_ex_rs2_addr    <= d_rs2;
        end
        // Data that's harmless to keep flowing even through a bubble
        // (all control signals above are already zeroed, so this
        // simply won't do anything on a flushed cycle).
        id_ex_pc          <= pc;
        id_ex_pc_plus4     <= pc_plus4;
        id_ex_rs1_data     <= rf_rs1_data;
        id_ex_rs2_data     <= rf_rs2_data;
        id_ex_imm          <= d_imm;
        id_ex_funct3        <= d_funct3;
        id_ex_alu_op        <= d_alu_op;
        id_ex_alu_src_imm   <= d_alu_src_imm;
        id_ex_mem_to_reg    <= d_mem_to_reg;
    end

    // =====================================================================
    // Stage 2: EX
    // =====================================================================

    // Forwarding: the instruction now in WB (EX/WB register output) may be
    // about to write a register this stage still needs.
    wire fwd_rs1 = wb_reg_write && (wb_rd_addr != 5'd0) && (wb_rd_addr == id_ex_rs1_addr);
    wire fwd_rs2 = wb_reg_write && (wb_rd_addr != 5'd0) && (wb_rd_addr == id_ex_rs2_addr);

    wire [31:0] rs1_fwd = fwd_rs1 ? wb_write_data : id_ex_rs1_data;
    wire [31:0] rs2_fwd = fwd_rs2 ? wb_write_data : id_ex_rs2_data;

    wire [31:0] alu_operand1 = id_ex_auipc ? id_ex_pc : rs1_fwd;
    wire [31:0] alu_operand2 = id_ex_alu_src_imm ? id_ex_imm : rs2_fwd;

    wire [31:0] alu_result;
    alu u_alu (
        .a       (alu_operand1),
        .b       (alu_operand2),
        .alu_op  (id_ex_alu_op),
        .result  (alu_result)
    );

    wire [31:0] target_adder = id_ex_pc + id_ex_imm;  // JAL / branch / AUIPC

    wire branch_cond;
    branch_unit u_branch (
        .rs1_val (rs1_fwd),
        .rs2_val (rs2_fwd),
        .funct3  (id_ex_funct3),
        .taken   (branch_cond)
    );

    wire branch_taken   = id_ex_branch && branch_cond;
    assign flush         = id_ex_jal || id_ex_jalr || branch_taken;
    wire [31:0] redirect_target = id_ex_jalr ? (alu_result & 32'hFFFF_FFFE)
                                              : target_adder;

    wire [31:0] ex_result = id_ex_lui               ? id_ex_imm       :
                             (id_ex_jal || id_ex_jalr) ? id_ex_pc_plus4 :
                             id_ex_auipc              ? target_adder    :
                                                         alu_result;

    // ---- EX/WB pipeline register ----
    reg  [31:0] ex_wb_result, ex_wb_store_data;
    reg  [4:0]  ex_wb_rd_addr;
    reg  [2:0]  ex_wb_funct3;
    reg         ex_wb_reg_write, ex_wb_mem_read, ex_wb_mem_write, ex_wb_mem_to_reg;

    always @(posedge clk) begin
        if (reset) begin
            ex_wb_reg_write  <= 1'b0;
            ex_wb_mem_read   <= 1'b0;
            ex_wb_mem_write  <= 1'b0;
            ex_wb_rd_addr    <= 5'd0;
        end else begin
            ex_wb_reg_write  <= id_ex_reg_write;
            ex_wb_mem_read   <= id_ex_mem_read;
            ex_wb_mem_write  <= id_ex_mem_write;
            ex_wb_rd_addr    <= id_ex_rd_addr;
        end
        ex_wb_result     <= ex_result;
        ex_wb_store_data <= rs2_fwd;
        ex_wb_funct3      <= id_ex_funct3;
        ex_wb_mem_to_reg   <= id_ex_mem_to_reg;
    end

    // =====================================================================
    // Stage 3: WB (data memory access + load alignment + register write)
    // =====================================================================
    assign dmem_addr  = ex_wb_result;
    assign dmem_read  = ex_wb_mem_read;
    assign dmem_write = ex_wb_mem_write;

    wire [1:0] byte_off = ex_wb_result[1:0];

    // ---- store alignment: shift write data into the right byte lane
    //      and assert the matching byte strobes ----
    reg [31:0] wdata_aligned;
    reg [3:0]  wstrb;
    always @(*) begin
        wdata_aligned = 32'd0;
        wstrb         = 4'b0000;
        if (ex_wb_mem_write) begin
            case (ex_wb_funct3)
                `F3_SB: begin
                    wdata_aligned = {4{ex_wb_store_data[7:0]}};
                    wstrb         = 4'b0001 << byte_off;
                end
                `F3_SH: begin
                    wdata_aligned = {2{ex_wb_store_data[15:0]}};
                    wstrb         = byte_off[1] ? 4'b1100 : 4'b0011;
                end
                default: begin // SW
                    wdata_aligned = ex_wb_store_data;
                    wstrb         = 4'b1111;
                end
            endcase
        end
    end
    assign dmem_wdata = wdata_aligned;
    assign dmem_wstrb = wstrb;

    // ---- load alignment: pick out the right byte/halfword/word and
    //      sign- or zero-extend it ----
    reg [31:0] load_value;
    always @(*) begin
        case (ex_wb_funct3)
            `F3_LB : case (byte_off)
                         2'd0: load_value = {{24{dmem_rdata[7]}},  dmem_rdata[7:0]};
                         2'd1: load_value = {{24{dmem_rdata[15]}}, dmem_rdata[15:8]};
                         2'd2: load_value = {{24{dmem_rdata[23]}}, dmem_rdata[23:16]};
                         default: load_value = {{24{dmem_rdata[31]}}, dmem_rdata[31:24]};
                     endcase
            `F3_LBU: case (byte_off)
                         2'd0: load_value = {24'd0, dmem_rdata[7:0]};
                         2'd1: load_value = {24'd0, dmem_rdata[15:8]};
                         2'd2: load_value = {24'd0, dmem_rdata[23:16]};
                         default: load_value = {24'd0, dmem_rdata[31:24]};
                     endcase
            `F3_LH : load_value = byte_off[1] ? {{16{dmem_rdata[31]}}, dmem_rdata[31:16]}
                                               : {{16{dmem_rdata[15]}}, dmem_rdata[15:0]};
            `F3_LHU: load_value = byte_off[1] ? {16'd0, dmem_rdata[31:16]}
                                               : {16'd0, dmem_rdata[15:0]};
            default: load_value = dmem_rdata; // LW
        endcase
    end

    assign wb_write_data = ex_wb_mem_to_reg ? load_value : ex_wb_result;
    assign wb_reg_write   = ex_wb_reg_write;
    assign wb_rd_addr     = ex_wb_rd_addr;

    // =====================================================================
    // PC update
    // =====================================================================
    always @(posedge clk) begin
        if (reset)
            pc <= RESET_PC;
        else if (flush)
            pc <= redirect_target;
        else
            pc <= pc_plus4;
    end

    assign dbg_pc      = pc;
    assign dbg_illegal = id_ex_illegal;

endmodule
