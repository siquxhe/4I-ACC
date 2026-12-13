`timescale 1ns/1ps
// T12 时序寄存器自检：PC / IR / CF
module tb_regs;
    reg  clk = 1'b0;
    reg  rst_n = 1'b0;
    always #10 clk = ~clk;

    // --- PC ---
    reg         pc_inc, pc_load;
    reg  [11:0] pc_target;
    wire [11:0] pc_q;
    pc_reg u_pc(.clk(clk), .rst_n(rst_n), .pc_inc(pc_inc), .pc_load(pc_load),
                .target(pc_target), .q(pc_q));

    // --- IR ---
    reg         ir_load;
    reg  [15:0] ir_d;
    wire [15:0] ir_q;
    ir_reg u_ir(.clk(clk), .rst_n(rst_n), .ir_load(ir_load), .d(ir_d), .q(ir_q));

    // --- CF ---
    reg         cf_we_a, cf_we_s;
    reg         adder_cout, shift_out;
    wire        cf_q;
    flag_reg u_cf(.clk(clk), .rst_n(rst_n),
                   .cf_we_a(cf_we_a), .adder_cout(adder_cout),
                   .cf_we_s(cf_we_s), .shift_out(shift_out), .q(cf_q));

    integer errors = 0;

    task check_pc(input [11:0] exp, input [8*8:1] tag);
        if (pc_q !== exp) begin errors = errors + 1; $display("PC %0s fail: got %h exp %h", tag, pc_q, exp); end
    endtask

    initial begin
        // 复位
        pc_inc = 1'b0; pc_load = 1'b0; pc_target = 12'h000;
        ir_load = 1'b0; ir_d = 16'h0000;
        cf_we_a = 1'b0; cf_we_s = 1'b0; adder_cout = 1'b0; shift_out = 1'b0;
        #5 rst_n = 1'b1;
        @(posedge clk); #1;
        check_pc(12'h000, "reset");
        if (ir_q !== 16'h0000) begin errors = errors + 1; $display("IR reset fail"); end
        if (cf_q !== 1'b0)     begin errors = errors + 1; $display("CF reset fail"); end

        // PC 自增
        pc_inc = 1'b1;
        @(posedge clk); #1; check_pc(12'h001, "inc1");
        @(posedge clk); #1; check_pc(12'h002, "inc2");

        // load 覆盖（优先级高于 inc）
        pc_load = 1'b1; pc_target = 12'h0AA;
        @(posedge clk); #1; check_pc(12'h0AA, "load");

        // 保持
        pc_load = 1'b0; pc_inc = 1'b0;
        @(posedge clk); #1; check_pc(12'h0AA, "hold");

        // 回绕：load 到 FFF 后自增回 000
        pc_load = 1'b1; pc_target = 12'hFFF;
        @(posedge clk); #1; check_pc(12'hFFF, "load-fff");
        pc_load = 1'b0; pc_inc = 1'b1;
        @(posedge clk); #1; check_pc(12'h000, "wrap");

        // IR load / 保持
        ir_load = 1'b1; ir_d = 16'h1234;
        @(posedge clk); #1;
        if (ir_q !== 16'h1234) begin errors = errors + 1; $display("IR load fail %h", ir_q); end
        ir_load = 1'b0; ir_d = 16'h0000;
        @(posedge clk); #1;
        if (ir_q !== 16'h1234) begin errors = errors + 1; $display("IR hold fail %h", ir_q); end

        // CF 加法写 / 保持 / 移位写
        cf_we_a = 1'b1; adder_cout = 1'b1;
        @(posedge clk); #1;
        if (cf_q !== 1'b1) begin errors = errors + 1; $display("CF add-write fail"); end
        cf_we_a = 1'b0;
        @(posedge clk); #1;
        if (cf_q !== 1'b1) begin errors = errors + 1; $display("CF hold fail"); end
        cf_we_s = 1'b1; shift_out = 1'b0;
        @(posedge clk); #1;
        if (cf_q !== 1'b0) begin errors = errors + 1; $display("CF shift-write fail"); end

        if (errors == 0) $display("PASS: all register checks");
        else              $display("FAIL: %0d register errors", errors);
        $finish;
    end
endmodule
