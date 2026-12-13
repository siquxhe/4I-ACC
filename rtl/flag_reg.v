// T5: 进位/移出位标志，两路独立写使能
module flag_reg(
    input  clk,
    input  rst_n,
    input  cf_we_a,
    input  adder_cout,
    input  cf_we_s,
    input  shift_out,
    output reg q
);
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            q <= 1'b0;
        else if (cf_we_a)
            q <= adder_cout;
        else if (cf_we_s)
            q <= shift_out;
    end
endmodule
