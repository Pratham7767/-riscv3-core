// Simulation-only data RAM. Byte-addressable, asynchronous read,
// byte-strobed synchronous write -- matches the core's dmem interface
// contract (see riscv3_core.v header comment for why the read is
// combinational).
module dmem #(
    parameter BYTES = 4096
) (
    input             clk,
    input      [31:0] addr,
    input             read,
    input             write,
    input      [3:0]  wstrb,
    input      [31:0] wdata,
    output     [31:0] rdata
);
    reg [7:0] mem [0:BYTES-1];
    integer i;

    initial begin
        for (i = 0; i < BYTES; i = i + 1)
            mem[i] = 8'd0;
    end

    wire [31:0] word_addr = {addr[31:2], 2'b00};

    assign rdata = { mem[word_addr+3], mem[word_addr+2],
                      mem[word_addr+1], mem[word_addr]   };

    always @(posedge clk) begin
        if (write) begin
            if (wstrb[0]) mem[word_addr]   <= wdata[7:0];
            if (wstrb[1]) mem[word_addr+1] <= wdata[15:8];
            if (wstrb[2]) mem[word_addr+2] <= wdata[23:16];
            if (wstrb[3]) mem[word_addr+3] <= wdata[31:24];
        end
    end
endmodule
