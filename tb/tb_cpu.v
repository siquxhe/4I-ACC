`timescale 1ns/1ps
// 系统首验：LOADI(正) -> STORE -> LOADI -> ADD(无进位) -> SHL -> SHR -> JC(不命中)
//            -> LOADI(-1) -> STORE -> LOADI -> ADD(进位,CF=1) -> JC(命中,回 PC=0)
// 期望最终 Acc=0x0000，CF=1，PC=0；mem[16]=2，mem[17]=0xFFFF
module tb_cpu;
    reg clk   = 1'b0;
    reg rst_n = 1'b0;

    always #10 clk = ~clk;

    cpu_top dut(.clk(clk), .rst_n(rst_n));

    integer i;
    reg [15:0] prog [0:15];

    initial begin
        //  0: LOADI 2    00 0 1 000000000010
        prog[0]  = 16'h1002;
        //  1: STORE 16  00 1 0 000000010000
        prog[1]  = 16'h2010;
        //  2: LOADI 3
        prog[2]  = 16'h1003;
        //  3: ADD 16    01 00000000010000
        prog[3]  = 16'h4010;
        //  4: SHL 1     11 0 00 0001 (amt@bit10:7)
        prog[4]  = 16'hC080;
        //  5: SHR 1     11 1 00 0001
        prog[5]  = 16'hE080;
        //  6: JC 0x000  10 00000000000000；CF=0，不命中，PC 继续自增
        prog[6]  = 16'h8000;
        //  7: LOADI -1  data=0xFFF 符号扩展
        prog[7]  = 16'h1FFF;
        //  8: STORE 17
        prog[8]  = 16'h2011;
        //  9: LOADI 1
        prog[9]  = 16'h1001;
        // 10: ADD 17
        prog[10] = 16'h4011;
        // 11: JC 0x000 ；CF=1，命中，PC=0
        prog[11] = 16'h8000;

        for (i = 0; i < 16; i = i + 1)
            dut.u_mem.mem[i] = prog[i];

        #50 rst_n = 1'b1;
        // 等带进位的 JC 命中拍（state=9 JC，CF=1），再打一拍使 pc_load 生效
        wait (dut.u_flags.cf === 1'b1 && dut.state_dbg === 4'd9);
        @(posedge clk);
        #1;

        if (dut.u_acc.q === 16'h0000 && dut.u_flags.cf === 1'b1 &&
            dut.u_pc.q  === 12'h000  &&
            dut.u_mem.mem[16] === 16'h0002 &&
            dut.u_mem.mem[17] === 16'hFFFF)
            $display("PASS: Acc=%h CF=%b PC=%h mem[16]=%h mem[17]=%h",
                     dut.u_acc.q, dut.u_flags.cf, dut.u_pc.q,
                     dut.u_mem.mem[16], dut.u_mem.mem[17]);
        else
            $display("FAIL: Acc=%h CF=%b PC=%h state=%d mem[16]=%h mem[17]=%h",
                     dut.u_acc.q, dut.u_flags.cf, dut.u_pc.q, dut.state_dbg,
                     dut.u_mem.mem[16], dut.u_mem.mem[17]);
        $finish;
    end
endmodule
