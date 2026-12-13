// T6: 累加器 + 输入 mux
// acc_src: 00=mem, 01=imm, 10=adder, 11=shifter; 03 预留
module acc_reg(
    input         clk,
    input         rst_n,
    input         acc_load,
    input  [1:0]  acc_src,
    input  [15:0] d_mem,
    input  [15:0] d_imm,
    input  [15:0] d_adder,
    input  [15:0] d_shifter,
    output reg [15:0] q
);
    reg [15:0] nxt;

    always @(*) begin
        case (acc_src)
            2'b00:   nxt = d_mem;
            2'b01:   nxt = d_imm;
            2'b10:   nxt = d_adder;
            2'b11:   nxt = d_shifter;
            default: nxt = d_mem;
        endcase
    end

    always @(posedge clk or negedge rst_n) begin
        // 规格：复位后 Acc 不定义；v1 置 0 保证仿真确定
        if (!rst_n)
            q <= 16'd0;
        else if (acc_load)
            q <= nxt;
    end
endmodule
