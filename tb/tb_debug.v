`timescale 1ns/1ps
// 周期跟踪调试台：跑主存初始化载荷（boot 程序），不手动灌程序。
module tb_debug;
    reg clk   = 1'b0;
    reg rst_n = 1'b0;
    always #10 clk = ~clk;

    cpu_top dut(.clk(clk), .rst_n(rst_n));

    initial begin
        #50 rst_n = 1'b1;
    end

    always @(posedge clk) begin
        $display("t=%03d state=%0d PC=%03h IR=%04h Acc=%04h CF=%b rdata=%04h op=%b dir=%b imm=%b",
                 $time, dut.state_dbg, dut.u_pc.q, dut.u_ir.q, dut.u_acc.q,
                 dut.u_flags.cf, dut.u_mem.rdata, dut.u_dec.op, dut.u_dec.dir, dut.u_dec.imm);
    end

    initial #400 $finish;
endmodule
