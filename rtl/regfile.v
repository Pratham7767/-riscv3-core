// 32 x 32-bit register file. x0 is hardwired to zero.
//
// "Write-first" read bypass: if this cycle's write address matches a read
// address, the read port returns the value being written instead of the
// stale stored value. This is what lets an instruction sitting in the
// combined Fetch/Decode stage safely read a register that a different
// instruction is writing back on the very same clock edge, without any
// extra forwarding hardware outside this module.
module regfile (
    input         clk,
    input         reset,
    input         we,
    input  [4:0]  rd_addr,
    input  [31:0] rd_data,
    input  [4:0]  rs1_addr,
    input  [4:0]  rs2_addr,
    output [31:0] rs1_data,
    output [31:0] rs2_data
);
    reg [31:0] regs [1:31];
    integer i;

    initial begin
        for (i = 1; i <= 31; i = i + 1)
            regs[i] = 32'd0;
    end

    assign rs1_data = (rs1_addr == 5'd0) ? 32'd0 :
                       (we && (rd_addr == rs1_addr)) ? rd_data : regs[rs1_addr];

    assign rs2_data = (rs2_addr == 5'd0) ? 32'd0 :
                       (we && (rd_addr == rs2_addr)) ? rd_data : regs[rs2_addr];

    always @(posedge clk) begin
        if (reset) begin
            for (i = 1; i <= 31; i = i + 1)
                regs[i] <= 32'd0;
        end else if (we && rd_addr != 5'd0) begin
            regs[rd_addr] <= rd_data;
        end
    end
endmodule
