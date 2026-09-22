// Simulation-only top level: wires the core up to a behavioral
// instruction ROM and data RAM so cocotb has a single DUT to drive.
// This module is NOT meant for synthesis -- it exists purely so the
// testbench has memories to initialize and inspect.
module soc_top #(
    parameter IMEM_WORDS = 1024,
    parameter DMEM_BYTES = 4096,
    parameter HEXFILE    = ""
) (
    input clk,
    input reset
);

    wire [31:0] imem_addr, imem_rdata;
    wire [31:0] dmem_addr, dmem_wdata, dmem_rdata;
    wire        dmem_read, dmem_write;
    wire [3:0]  dmem_wstrb;

    riscv3_core u_core (
        .clk         (clk),
        .reset       (reset),
        .imem_addr   (imem_addr),
        .imem_rdata  (imem_rdata),
        .dmem_addr   (dmem_addr),
        .dmem_read   (dmem_read),
        .dmem_write  (dmem_write),
        .dmem_wstrb  (dmem_wstrb),
        .dmem_wdata  (dmem_wdata),
        .dmem_rdata  (dmem_rdata),
        .dbg_pc      (),
        .dbg_illegal ()
    );

    imem #(
        .WORDS   (IMEM_WORDS),
        .HEXFILE (HEXFILE)
    ) u_imem (
        .addr  (imem_addr),
        .rdata (imem_rdata)
    );

    dmem #(
        .BYTES (DMEM_BYTES)
    ) u_dmem (
        .clk   (clk),
        .addr  (dmem_addr),
        .read  (dmem_read),
        .write (dmem_write),
        .wstrb (dmem_wstrb),
        .wdata (dmem_wdata),
        .rdata (dmem_rdata)
    );

    // Simulation-only waveform dump, harmless if never opened.
    initial begin
        $dumpfile("waves.vcd");
        $dumpvars(0, soc_top);
    end

endmodule
