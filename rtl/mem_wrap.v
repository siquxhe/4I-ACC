// T8: 单端口同步 B-SRAM 封装 + 地址页译码
// 地址映射（12 位）：
//   0x000-0x0FF 主存 RAM（256 字）
//   0x100-0x17F MMIO 页（v1 读返 0、写忽略，端口预留）
//   0x180-0xFFF 保留页（读返 0、写忽略，不产生主存写使能）
//
// 上电初始化载荷：boot 程序 + 常驻常数由 initial 块载入，综合时进 B-SRAM
// INIT_RAM；复位（rst_n）只清 PC/IR/标志/Acc，不重载主存。布局见 docs/boot-image.md。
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

    // 初始化载荷：先全清，再写入 boot 代码与常驻常数
    initial begin
        for (k = 0; k < DEPTH; k = k + 1)
            mem[k] = 16'h0000;

        // --- boot 代码 0x000-0x00B（12 字）---
        mem[12'h000] = 16'h1002;  // LOADI 2
        mem[12'h001] = 16'h2010;  // STORE 16
        mem[12'h002] = 16'h1003;  // LOADI 3
        mem[12'h003] = 16'h4010;  // ADD 16
        mem[12'h004] = 16'hC080;  // SHL 1
        mem[12'h005] = 16'hE080;  // SHR 1
        mem[12'h006] = 16'h8000;  // JC  0x000（CF=0，不命中）
        mem[12'h007] = 16'h1FFF;  // LOADI -1
        mem[12'h008] = 16'h2011;  // STORE 17
        mem[12'h009] = 16'h1001;  // LOADI 1
        mem[12'h00A] = 16'h4011;  // ADD 17
        mem[12'h00B] = 16'h8000;  // JC  0x000（CF=1，命中回 0）

        // --- 常驻常数 0x0E0-0x0E3 ---
        mem[12'h0E0] = 16'h8000;  // 补码偏置
        mem[12'h0E1] = 16'hFFFF;  // 全 1 / 反码
        mem[12'h0E2] = 16'h0001;  // 常数 1
        mem[12'h0E3] = 16'h0000;  // 常数 0
    end

    always @(posedge clk) begin
        if (we && ram_page)
            mem[addr[7:0]] <= wdata;
        rdata <= ram_page ? mem[addr[7:0]] : 16'h0000;
    end
endmodule
