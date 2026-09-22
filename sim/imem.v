// Simulation-only instruction ROM. Word-addressed internally, byte
// address on the port (matches how the core drives imem_addr = pc).
module imem #(
    parameter WORDS    = 1024,
    parameter HEXFILE  = ""
) (
    input      [31:0] addr,
    output     [31:0] rdata
);
    reg [31:0] mem [0:WORDS-1];

    initial begin
        if (HEXFILE != "")
            $readmemh(HEXFILE, mem);
    end

    assign rdata = mem[addr[31:2]];
endmodule
