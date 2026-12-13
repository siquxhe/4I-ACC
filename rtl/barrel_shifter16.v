// T7: 16 位桶形移位器
// sdir : 0 左移, 1 右移
// stype: 00 逻辑(填0), 01 算术右移(填符号位), 10/11 预留(v1 按逻辑处理)
// outbit: 链尾移出位，供 CF 锁存
module barrel_shifter16(
    input  [15:0] din,
    input         sdir,
    input  [1:0]  stype,
    input  [3:0]  amt,
    output [15:0] dout,
    output        outbit
);
    integer i;
    reg [15:0] cur;
    reg        out;
    reg        arith;

    always @(*) begin
        cur   = din;
        out   = 1'b0;
        arith = (stype == 2'b01);
        for (i = 0; i < 16; i = i + 1) begin
            if (i < amt) begin
                if (sdir == 1'b0) begin
                    out = cur[15];
                    cur = {cur[14:0], 1'b0};
                end else begin
                    out = cur[0];
                    cur = arith ? {cur[15], cur[15:1]} : {1'b0, cur[15:1]};
                end
            end
        end
    end

    assign dout   = cur;
    assign outbit = out;
endmodule
