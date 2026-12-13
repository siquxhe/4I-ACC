`timescale 1ns/1ps
// T8 主存页译码覆盖：RAM 页读写往返；MMIO/保留页写忽略、读返 0
module tb_mem;
    reg         clk = 1'b0;
    reg  [11:0] addr;
    reg  [15:0] wdata;
    reg         we;
    wire [15:0] rdata;

    mem_wrap #(.DEPTH(256)) u_mem(
        .clk(clk), .addr(addr), .wdata(wdata), .we(we), .rdata(rdata)
    );

    always #10 clk = ~clk;
    integer errors = 0;

    task step; begin @(posedge clk); #1; end endtask

    initial begin
        // RAM 页写 0x1234 @0x010
        addr = 12'h010; wdata = 16'h1234; we = 1'b1; step;
        addr = 12'h010; we = 1'b0; step;
        if (rdata !== 16'h1234) begin errors = errors + 1; $display("RAM readback fail %h", rdata); end

        // MMIO 页 0x100 写 0xAAAA，读应返 0
        addr = 12'h100; wdata = 16'hAAAA; we = 1'b1; step;
        addr = 12'h100; we = 1'b0; step;
        if (rdata !== 16'h0000) begin errors = errors + 1; $display("MMIO read should be 0, got %h", rdata); end

        // 保留页 0x200 写忽略，读返 0
        addr = 12'h200; wdata = 16'h5555; we = 1'b1; step;
        addr = 12'h200; we = 1'b0; step;
        if (rdata !== 16'h0000) begin errors = errors + 1; $display("reserved read should be 0, got %h", rdata); end

        // RAM 页内容未被 MMIO/保留写破坏
        addr = 12'h010; step;
        if (rdata !== 16'h1234) begin errors = errors + 1; $display("RAM corrupted after MMIO/reserved writes"); end

        if (errors == 0) $display("PASS: memory page checks");
        else              $display("FAIL: %0d memory errors", errors);
        $finish;
    end
endmodule
