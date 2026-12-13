// T5: 状态标志寄存器（CF / N / Z / V）
// add_we：ADD 组写 CF/N/Z/V；shift_we：SHIFT 组写 CF/N/Z，V 保持
module flag_reg(
    input         clk,
    input         rst_n,
    input         add_we,
    input         adder_cout,
    input         adder_n,
    input         adder_z,
    input         adder_v,
    input         shift_we,
    input         shift_cout,
    input         shift_n,
    input         shift_z,
    output reg    cf,
    output reg    n,
    output reg    z,
    output reg    v
);
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cf <= 1'b0;
            n  <= 1'b0;
            z  <= 1'b0;
            v  <= 1'b0;
        end else if (add_we) begin
            cf <= adder_cout;
            n  <= adder_n;
            z  <= adder_z;
            v  <= adder_v;
        end else if (shift_we) begin
            cf <= shift_cout;
            n  <= shift_n;
            z  <= shift_z;
            // V 保持
        end
    end
endmodule
