// T4: 指令寄存器
module ir_reg(
    input         clk,
    input         rst_n,
    input         ir_load,
    input  [15:0] d,
    output reg [15:0] q
);
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            q <= 16'd0;
        else if (ir_load)
            q <= d;
    end
endmodule
