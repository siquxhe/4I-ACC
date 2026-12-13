`timescale 1ns/1ps
// T12 时序寄存器自检：PC / IR / 状态标志（CF/N/Z/V）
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

    // --- 标志 CF/N/Z/V ---
    reg         add_we, shift_we;
    reg         adder_cout, adder_n, adder_z, adder_v;
    reg         shift_cout, shift_n, shift_z;
    wire        cf, n, z, v;
    flag_reg u_flags(
        .clk(clk), .rst_n(rst_n),
        .add_we(add_we),
        .adder_cout(adder_cout), .adder_n(adder_n),
        .adder_z(adder_z), .adder_v(adder_v),
        .shift_we(shift_we),
        .shift_cout(shift_cout), .shift_n(shift_n), .shift_z(shift_z),
        .cf(cf), .n(n), .z(z), .v(v)
    );

    integer errors = 0;

    task check_pc(input [11:0] exp, input [8*8:1] tag);
        if (pc_q !== exp) begin errors = errors + 1; $display("PC %0s fail: got %h exp %h", tag, pc_q, exp); end
    endtask

    initial begin
        // 复位
        pc_inc = 1'b0; pc_load = 1'b0; pc_target = 12'h000;
        ir_load = 1'b0; ir_d = 16'h0000;
        add_we = 1'b0; shift_we = 1'b0;
        adder_cout = 1'b0; adder_n = 1'b0; adder_z = 1'b0; adder_v = 1'b0;
        shift_cout = 1'b0; shift_n = 1'b0; shift_z = 1'b0;
        #5 rst_n = 1'b1;
        @(posedge clk); #1;
        check_pc(12'h000, "reset");
        if (ir_q !== 16'h0000) begin errors = errors + 1; $display("IR reset fail"); end
        if (cf !== 1'b0 || n !== 1'b0 || z !== 1'b0 || v !== 1'b0)
            begin errors = errors + 1; $display("flags reset fail"); end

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

        // ADD 组写 CF/N/Z/V：cout=1, n=1, z=0, v=1
        add_we = 1'b1;
        adder_cout = 1'b1; adder_n = 1'b1; adder_z = 1'b0; adder_v = 1'b1;
        @(posedge clk); #1;
        if (cf !== 1'b1 || n !== 1'b1 || z !== 1'b0 || v !== 1'b1)
            begin errors = errors + 1; $display("ADD flags write fail cf=%b n=%b z=%b v=%b", cf, n, z, v); end

        // 保持
        add_we = 1'b0;
        @(posedge clk); #1;
        if (cf !== 1'b1 || n !== 1'b1 || z !== 1'b0 || v !== 1'b1)
            begin errors = errors + 1; $display("flags hold fail"); end

        // SHIFT 组写 CF/N/Z，V 保持：cout=0, n=0, z=1
        shift_we = 1'b1;
        shift_cout = 1'b0; shift_n = 1'b0; shift_z = 1'b1;
        @(posedge clk); #1;
        if (cf !== 1'b0 || n !== 1'b0 || z !== 1'b1)
            begin errors = errors + 1; $display("SHIFT flags write fail cf=%b n=%b z=%b", cf, n, z); end
        if (v !== 1'b1)
            begin errors = errors + 1; $display("SHIFT should preserve V, got %b", v); end

        if (errors == 0) $display("PASS: all register checks");
        else              $display("FAIL: %0d register errors", errors);
        $finish;
    end
endmodule
