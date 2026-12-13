// T2: 12 位立即数符号扩展到 16 位
module imm_extender(
    input  [11:0] din,
    output [15:0] dout
);
    assign dout = {{4{din[11]}}, din};
endmodule
