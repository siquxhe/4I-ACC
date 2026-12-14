// T1: 16 位加法器
// inv_b: B 端反相使能，1 时 b_eff = ~b（合成减法/取反/求补）；0 时 b_eff = b
// cout：无符号进位（CF）；v：有符号溢出（V），同号相加结果异号
module adder16(
    input  [15:0] a,
    input  [15:0] b,
    input         inv_b,
    output [15:0] sum,
    output        cout,
    output        v
);
    wire [15:0] b_eff = inv_b ? ~b : b;

    assign {cout, sum} = a + b_eff;
    // 两操作数同号且结果异号 => 补码溢出
    assign v = (~(a[15] ^ b_eff[15])) & (sum[15] ^ a[15]);
endmodule
