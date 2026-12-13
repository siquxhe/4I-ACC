// T1: 16 位无符号加法器，cout 为 bit15 进位
module adder16(
    input  [15:0] a,
    input  [15:0] b,
    output [15:0] sum,
    output        cout
);
    assign {cout, sum} = a + b;
endmodule
