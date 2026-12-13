// T8: 单端口同步 B-SRAM 封装
// DEPTH 字；地址 12 位；同步读（rdata 下一拍），单端口读写分时
module mem_wrap #(
    parameter DEPTH = 256,
    parameter AW    = 12
)(
    input             clk,
    input  [AW-1:0]   addr,
    input  [15:0]    wdata,
    input             we,
    output reg [15:0] rdata
);
    (* keep *) reg [15:0] mem [0:DEPTH-1];

    always @(posedge clk) begin
        if (we)
            mem[addr] <= wdata;
        rdata <= mem[addr];
    end
endmodule
