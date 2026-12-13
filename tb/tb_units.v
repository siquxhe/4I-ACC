`timescale 1ns/1ps
// 单元自检：加法器 / 符号扩展 / 桶形移位器 / 译码器
module tb_units;
    reg  [15:0] a, b;
    wire [15:0] sum;
    wire        cout, v;
    adder16 u_add(.a(a), .b(b), .sum(sum), .cout(cout), .v(v));

    reg  [11:0] din;
    wire [15:0] dout;
    imm_extender u_imm(.din(din), .dout(dout));

    reg  [15:0] sh_din;
    reg         sh_sdir;
    reg  [1:0]  sh_type;
    reg  [3:0]  sh_amt;
    wire [15:0] sh_dout;
    wire        sh_out;
    barrel_shifter16 u_sh(
        .din(sh_din), .sdir(sh_sdir), .stype(sh_type), .amt(sh_amt),
        .dout(sh_dout), .outbit(sh_out)
    );

    reg  [15:0] IR;
    wire [1:0]  op;
    wire        dir, imm, sdir, illegal;
    wire [11:0] data;
    wire [13:0] addr, target;
    wire [1:0]  stype;
    wire [3:0]  amt;
    decoder u_dec(
        .IR(IR), .op(op), .dir(dir), .imm(imm), .data(data),
        .addr(addr), .target(target), .sdir(sdir), .stype(stype),
        .amt(amt), .illegal(illegal)
    );

    integer errors = 0;

    initial begin
        // --- adder ---
        a = 16'h0000; b = 16'h0000; #1;
        if (sum !== 16'h0000 || cout !== 1'b0) begin errors = errors + 1; $display("adder 0 fail"); end
        a = 16'hFFFF; b = 16'h0001; #1;
        if (sum !== 16'h0000 || cout !== 1'b1) begin errors = errors + 1; $display("adder FFFF+1 fail"); end
        a = 16'h8000; b = 16'h8000; #1;
        if (sum !== 16'h0000 || cout !== 1'b1) begin errors = errors + 1; $display("adder 8000+8000 fail"); end
        // 有符号溢出 V/N/Z：7FFF+1=8000，V=1,N=1,Z=0,CF=0
        a = 16'h7FFF; b = 16'h0001; #1;
        if (sum !== 16'h8000 || cout !== 1'b0 || v !== 1'b1 || sum[15] !== 1'b1 || sum === 16'h0000)
            begin errors = errors + 1; $display("adder ovf+ fail sum=%h v=%b", sum, v); end
        // 8000+8000=0000，V=1,Z=1,N=0,CF=1
        a = 16'h8000; b = 16'h8000; #1;
        if (sum !== 16'h0000 || cout !== 1'b1 || v !== 1'b1 || sum[15] !== 1'b0 || sum !== 16'h0000)
            begin errors = errors + 1; $display("adder ovf- fail sum=%h v=%b", sum, v); end
        // FFFF+1=0000，跨符号不溢出，V=0,Z=1,CF=1
        a = 16'hFFFF; b = 16'h0001; #1;
        if (sum !== 16'h0000 || cout !== 1'b1 || v !== 1'b0 || sum !== 16'h0000)
            begin errors = errors + 1; $display("adder no-ovf fail sum=%h v=%b", sum, v); end

        // --- imm extender ---
        din = 12'h7FF; #1;
        if (dout !== 16'h07FF) begin errors = errors + 1; $display("imm pos fail %h", dout); end
        din = 12'h800; #1;
        if (dout !== 16'hF800) begin errors = errors + 1; $display("imm neg fail %h", dout); end

        // --- shifter ---
        sh_din = 16'h000A; sh_sdir = 1'b0; sh_type = 2'b00; sh_amt = 4'd1; #1;
        if (sh_dout !== 16'h0014 || sh_out !== 1'b0) begin errors = errors + 1; $display("shl fail %h out=%b", sh_dout, sh_out); end
        sh_din = 16'h000A; sh_sdir = 1'b1; sh_type = 2'b00; sh_amt = 4'd1; #1;
        if (sh_dout !== 16'h0005 || sh_out !== 1'b0) begin errors = errors + 1; $display("shr fail %h", sh_dout); end
        sh_din = 16'h8000; sh_sdir = 1'b1; sh_type = 2'b01; sh_amt = 4'd1; #1;
        if (sh_dout !== 16'hC000 || sh_out !== 1'b0) begin errors = errors + 1; $display("sar fail %h", sh_dout); end
        // amt=0 直通
        sh_din = 16'h000A; sh_sdir = 1'b0; sh_type = 2'b00; sh_amt = 4'd0; #1;
        if (sh_dout !== 16'h000A || sh_out !== 1'b0) begin errors = errors + 1; $display("amt0 fail %h", sh_dout); end
        // 左移 15：0x0001 -> 0x8000，链尾移出 0
        sh_din = 16'h0001; sh_sdir = 1'b0; sh_type = 2'b00; sh_amt = 4'd15; #1;
        if (sh_dout !== 16'h8000 || sh_out !== 1'b0) begin errors = errors + 1; $display("shl15 fail %h out=%b", sh_dout, sh_out); end
        // 逻辑右移 15：0x8000 -> 0x0001，1 止于 bit0，链尾移出 0
        sh_din = 16'h8000; sh_sdir = 1'b1; sh_type = 2'b00; sh_amt = 4'd15; #1;
        if (sh_dout !== 16'h0001 || sh_out !== 1'b0) begin errors = errors + 1; $display("shr15 fail %h out=%b", sh_dout, sh_out); end
        // 逻辑右移 1：0x0001 -> 0x0000，移出位 1
        sh_din = 16'h0001; sh_sdir = 1'b1; sh_type = 2'b00; sh_amt = 4'd1; #1;
        if (sh_dout !== 16'h0000 || sh_out !== 1'b1) begin errors = errors + 1; $display("shr1 out fail %h out=%b", sh_dout, sh_out); end

        // --- decoder: LOADI 2 ---
        IR = 16'h1002; #1;
        if (op !== 2'b00 || dir !== 1'b0 || imm !== 1'b1 || data !== 12'h002 || illegal !== 1'b0)
            begin errors = errors + 1; $display("dec loadi fail"); end
        // --- decoder: illegal dir=1 imm=1 ---
        IR = 16'h3000; #1;
        if (illegal !== 1'b1) begin errors = errors + 1; $display("dec illegal fail"); end

        if (errors == 0) $display("PASS: all unit checks");
        else             $display("FAIL: %0d unit errors", errors);
        $finish;
    end
endmodule
