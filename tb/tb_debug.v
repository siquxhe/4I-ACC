`timescale 1ns/1ps
module tb_debug;
    reg clk   = 1'b0;
    reg rst_n = 1'b0;
    always #10 clk = ~clk;

    cpu_top dut(.clk(clk), .rst_n(rst_n));

    integer i;
    reg [15:0] prog [0:15];

    initial begin
        prog[0] = 16'h1002;
        prog[1] = 16'h2010;
        prog[2] = 16'h1003;
        prog[3] = 16'h4010;
        prog[4] = 16'hC080;
        prog[5] = 16'hE080;
        for (i = 0; i < 16; i = i + 1)
            dut.u_mem.mem[i] = prog[i];
        #50 rst_n = 1'b1;
    end

    always @(posedge clk) begin
        $display("t=%03d state=%0d PC=%03h IR=%04h Acc=%04h CF=%b rdata=%04h op=%b dir=%b imm=%b",
                 $time, dut.state_dbg, dut.u_pc.q, dut.u_ir.q, dut.u_acc.q,
                 dut.u_flags.cf, dut.u_mem.rdata, dut.u_dec.op, dut.u_dec.dir, dut.u_dec.imm);
    end

    initial #400 $finish;
endmodule
