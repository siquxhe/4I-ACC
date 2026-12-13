`timescale 1ns/1ps
// 系统首验：主存上电初始化载荷（boot 程序 + 常驻常数）直接驱动 CPU。
// boot：LOADI(正) -> STORE -> LOADI -> ADD(无进位) -> SHL -> SHR -> JC(不命中)
//       -> LOADI(-1) -> STORE -> LOADI -> ADD(进位,CF=1) -> JC(命中,回 PC=0)
// 期望最终 Acc=0x0000，CF=1，PC=0；mem[16]=2，mem[17]=0xFFFF；
// 常驻常数 mem[0xE0]=0x8000，mem[0xE1]=0xFFFF。
module tb_cpu;
    reg clk   = 1'b0;
    reg rst_n = 1'b0;

    always #10 clk = ~clk;

    cpu_top dut(.clk(clk), .rst_n(rst_n));

    integer errors = 0;

    initial begin
        // 复位前核对主存初始化载荷已载入
        #1;
        if (dut.u_mem.mem[12'h000] !== 16'h1002) begin
            errors = errors + 1;
            $display("FAIL: boot word[0]=%h", dut.u_mem.mem[12'h000]);
        end
        if (dut.u_mem.mem[12'h0E0] !== 16'h8000) begin
            errors = errors + 1;
            $display("FAIL: const[E0]=%h", dut.u_mem.mem[12'h0E0]);
        end
        if (dut.u_mem.mem[12'h0E1] !== 16'hFFFF) begin
            errors = errors + 1;
            $display("FAIL: const[E1]=%h", dut.u_mem.mem[12'h0E1]);
        end

        #50 rst_n = 1'b1;
        // 等带进位的 JC 命中拍（state=9 JC，CF=1），再打一拍使 pc_load 生效
        wait (dut.u_flags.cf === 1'b1 && dut.state_dbg === 4'd9);
        @(posedge clk);
        #1;

        if (dut.u_acc.q !== 16'h0000) begin
            errors = errors + 1;
            $display("FAIL: Acc=%h", dut.u_acc.q);
        end
        if (dut.u_flags.cf !== 1'b1) begin
            errors = errors + 1;
            $display("FAIL: CF=%b", dut.u_flags.cf);
        end
        if (dut.u_pc.q !== 12'h000) begin
            errors = errors + 1;
            $display("FAIL: PC=%h", dut.u_pc.q);
        end
        if (dut.u_mem.mem[16] !== 16'h0002) begin
            errors = errors + 1;
            $display("FAIL: mem[16]=%h", dut.u_mem.mem[16]);
        end
        if (dut.u_mem.mem[17] !== 16'hFFFF) begin
            errors = errors + 1;
            $display("FAIL: mem[17]=%h", dut.u_mem.mem[17]);
        end

        if (errors == 0)
            $display("PASS: Acc=%h CF=%b PC=%h mem[16]=%h mem[17]=%h",
                     dut.u_acc.q, dut.u_flags.cf, dut.u_pc.q,
                     dut.u_mem.mem[16], dut.u_mem.mem[17]);
        else
            $display("FAIL: %0d system errors", errors);
        $finish;
    end
endmodule
