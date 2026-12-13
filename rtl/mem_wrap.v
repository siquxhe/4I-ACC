// T8: 单端口同步 B-SRAM 封装 + 地址页译码
// 地址映射（12 位）：
//   0x000-0x0FF 主存 RAM（256 字）
//   0x100-0x17F MMIO 页（v1 读返 0、写忽略，端口预留）
//   0x180-0xFFF 保留页（读返 0、写忽略，不产生主存写使能）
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
    integer k;

    // 主存页：高 4 位为 0
    wire ram_page = (addr[AW-1:8] == 4'h0);

    // 上电清零，避免仿真 X；真实 boot 程序后续由初始化载荷/加载流程注入
    initial begin
        for (k = 0; k < DEPTH; k = k + 1)
            mem[k] = 16'h0000;
    end

    always @(posedge clk) begin
        if (we && ram_page)
            mem[addr[7:0]] <= wdata;
        rdata <= ram_page ? mem[addr[7:0]] : 16'h0000;
    end
endmodule
