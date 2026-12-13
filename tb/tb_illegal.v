`timescale 1ns/1ps
// 非法组合覆盖：op=00 且 dir=1 且 imm=1（0x3000）
// 核对：进入 ILLEGAL(11)，期间不写主存、不改 Acc、CF 保持，随后回 FETCH
module tb_illegal;
    reg clk   = 1'b0;
    reg rst_n = 1'b0;
    always #10 clk = ~clk;

    cpu_top dut(.clk(clk), .rst_n(rst_n));

    integer errors = 0;

    initial begin
        dut.u_mem.mem[0] = 16'h3000;   // 非法指令
        #50 rst_n = 1'b1;

        // 等待进入 ILLEGAL
        wait (dut.state_dbg === 4'd11);
        #1;
        if (dut.u_fsm.mem_we !== 1'b0) begin errors = errors + 1; $display("ILLEGAL mem_we should be 0"); end
        if (dut.u_acc.q !== 16'h0000) begin errors = errors + 1; $display("ILLEGAL Acc changed: %h", dut.u_acc.q); end
        if (dut.u_flags.cf !== 1'b0)      begin errors = errors + 1; $display("ILLEGAL CF changed: %b", dut.u_flags.cf); end
        if (dut.u_mem.mem[0] !== 16'h3000) begin errors = errors + 1; $display("ILLEGAL mem[0] overwritten"); end

        // 下一周期回 FETCH
        wait (dut.state_dbg === 4'd1);
        #1;
        if (dut.state_dbg !== 4'd1) begin errors = errors + 1; $display("ILLEGAL did not return to FETCH"); end

        if (errors == 0) $display("PASS: illegal-state checks");
        else              $display("FAIL: %0d illegal errors", errors);
        $finish;
    end
endmodule
