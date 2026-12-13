// T1: 16 位加法器
// cout：无符号进位（CF）；v：有符号溢出（V），同号相加结果异号
module adder16(
    input  [15:0] a,
    input  [15:0] b,
    output [15:0] sum,
    output        cout,
    output        v
);
    assign {cout, sum} = a + b;
    // 两操作数同号且结果异号 => 补码溢出
    assign v = (~(a[15] ^ b[15])) & (sum[15] ^ a[15]);
endmodule
