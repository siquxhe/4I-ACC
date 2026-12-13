// T3: 12 位程序计数器，load 优先级高于 inc
module pc_reg(
    input         clk,
    input         rst_n,
    input         pc_inc,
    input         pc_load,
    input  [11:0] target,
    output reg [11:0] q
);
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            q <= 12'd0;
        else if (pc_load)
            q <= target;
        else if (pc_inc)
            q <= q + 12'd1;
    end
endmodule
