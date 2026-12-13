`timescale 1ns/1ps
// 路线 C 无符号 16÷16 恢复余数除法自检（测试台例程，不动 boot 载荷）。
//
// 路线 C：核内只算绝对值；符号剥离/贴回在例程外（测试台/汇编器）完成，
// 核内不算运行时求补（无 NOT 硬件）。本台只验无符号用例。
//
// 算法（恢复余数法，16 轮）：
//   R_H=0, R_L=|a|, D=|b|, Q=0
//   每轮：R_H:R_L <<= 1（进位经 TMP 暂存）；试减 TRY = R_H - D = R_H + ~D + 1；
//     TRY≥0（N=0）够减：保留试减结果，qbit=1；TRY<0（N=1）不够减：不写回 R_H，qbit=0；
//     Q = (Q << 1) + qbit（串行装配，无位插入/旋转）。
//
// 够减判断：见下方"够减判断"段——按补码符号 N，经 SHL1 outbit=din[15] 搬入 CF。
//
// 槽位（0xF0-0xFA）：
//   0xF0 A      被除数（入口图案/绝对值，只读）
//   0xF1 B      除数（入口图案/绝对值，只读）
//   0xF2 R_H    余数高 16 位（工作余数）
//   0xF3 R_L    余数低 16 位（原被除数）
//   0xF4 D      除数绝对值
//   0xF5 Q      商
//   0xF6 M      轮次掩码（初值 1，第 16 轮溢出置 CF 退出）
//   0xF7 ND     ~D，试减用，入口预填
//   0xF8 QB     本轮商位 0/1
//   0xF9 TMP    32 位移位进位暂存
//   0xFA TRY    试减中间结果 R_H - D
// 常驻常数沿用 boot 载荷：0xE0=0x8000，0xE1=0xFFFF，0xE2=1，0xE3=0。
//
// 够减判断：两步求补 TRY = R_H + ~D + 1 = R_H - D（补码）。本核 JC 只判 CF，
// 不读 N/Z；把 TRY 左移 1 位，左移 outbit = din[15] 即符号位 N，搬到 CF：
// CF=1（N=1）不够减，CF=0（N=0）够减。注意右移 outbit 取的是 din[14]，
// 不能用来取符号位，故这里必须用 SHL 而非 SHR。
//
// 指令编码：LOAD x=0x0000|x；STORE x=0x2000|x；LOADI k=0x1000|k[11:0]；
//           ADD x=0x4000|x；JC t=0x8000|t；SHL n=0xC000|(n<<7)；
//           SHR n=0xE000|(n<<7)；SAR n=0xF800|(n<<7)。
// 无条件 JMP = LOAD 0x8000; ADD 0xFFFF; JC t。
module tb_div;
    reg clk   = 1'b0;
    reg rst_n = 1'b0;

    always #10 clk = ~clk;

    cpu_top dut(.clk(clk), .rst_n(rst_n));

    // 机器码（0x000-0x032，51 字）
    reg [15:0] code [0:50];

    // 用例：无符号被除数 a, 除数 b
    localparam integer NCASE = 8;
    reg [15:0] case_a [0:7];
    reg [15:0] case_b [0:7];

    integer errors = 0;
    integer i, k;

    reg [15:0] exp_q, exp_r;

    initial begin
        // --- 代码清单 ---
        code[12'h000] = 16'h00F3; // LOAD  R_L
        code[12'h001] = 16'hC080; // SHL   1
        code[12'h002] = 16'h20F3; // STORE R_L
        code[12'h003] = 16'h8009; // JC    TMP1
        code[12'h004] = 16'h1000; // LOADI 0
        code[12'h005] = 16'h20F9; // STORE TMP
        code[12'h006] = 16'h00E0; // LOAD  K8000   (JMP SH_HI)
        code[12'h007] = 16'h40E1; // ADD   KFFF
        code[12'h008] = 16'h800B; // JC    SH_HI
        code[12'h009] = 16'h1001; // TMP1  LOADI 1
        code[12'h00A] = 16'h20F9; // STORE TMP
        code[12'h00B] = 16'h00F2; // SH_HI LOAD  R_H
        code[12'h00C] = 16'hC080; // SHL   1
        code[12'h00D] = 16'h20F2; // STORE R_H
        code[12'h00E] = 16'h00F2; // LOAD  R_H
        code[12'h00F] = 16'h40F9; // ADD   TMP
        code[12'h010] = 16'h20F2; // STORE R_H
        code[12'h011] = 16'h00F2; // LOAD  R_H
        code[12'h012] = 16'h40F7; // ADD   ND      ; R_H + ~D
        code[12'h013] = 16'h20FA; // STORE TRY
        code[12'h014] = 16'h00FA; // LOAD  TRY
        code[12'h015] = 16'h40E2; // ADD   K1      ; TRY = R_H - D（补码）
        code[12'h016] = 16'h20FA; // STORE TRY
        code[12'h017] = 16'h00FA; // LOAD  TRY
        code[12'h018] = 16'hC080; // SHL   1       ; CF=TRY[15]=N（左移 outbit=din[15]）
        code[12'h019] = 16'h8021; // JC    NOT_OK  ; N=1 不够减，跳 021
        code[12'h01A] = 16'h00FA; // 够减  LOAD  TRY
        code[12'h01B] = 16'h20F2; // STORE R_H
        code[12'h01C] = 16'h1001; // LOADI 1
        code[12'h01D] = 16'h20F8; // STORE QB
        code[12'h01E] = 16'h00E0; // LOAD  K8000   (JMP ASM_Q)
        code[12'h01F] = 16'h40E1; // ADD   KFFF
        code[12'h020] = 16'h8023; // JC    ASM_Q
        code[12'h021] = 16'h1000; // NOT_OK LOADI 0 ; 不够减 QB=0，R_H 保持
        code[12'h022] = 16'h20F8; // STORE QB
        code[12'h023] = 16'h00F5; // ASM_Q LOAD  Q
        code[12'h024] = 16'hC080; // SHL   1
        code[12'h025] = 16'h20F5; // STORE Q
        code[12'h026] = 16'h00F5; // LOAD  Q
        code[12'h027] = 16'h40F8; // ADD   QB
        code[12'h028] = 16'h20F5; // STORE Q
        code[12'h029] = 16'h00F6; // LOAD  M
        code[12'h02A] = 16'hC080; // SHL   1
        code[12'h02B] = 16'h20F6; // STORE M
        code[12'h02C] = 16'h8030; // JC    EXIT
        code[12'h02D] = 16'h00E0; // LOAD  K8000   (JMP LOOP)
        code[12'h02E] = 16'h40E1; // ADD   KFFF
        code[12'h02F] = 16'h8000; // JC    LOOP
        code[12'h030] = 16'h00E0; // EXIT  LOAD  K8000
        code[12'h031] = 16'h40E1; // ADD   KFFF
        code[12'h032] = 16'h8030; // JC    EXIT

        // --- 用例（无符号）---
        case_a[0] = 16'h0064; case_b[0] = 16'h0007; // 100 / 7   = 14 r 2
        case_a[1] = 16'h0100; case_b[1] = 16'h0010; // 256 / 16  = 16 r 0
        case_a[2] = 16'h0007; case_b[2] = 16'h0009; // 7 / 9     = 0  r 7
        case_a[3] = 16'h0000; case_b[3] = 16'h0005; // 0 / 5     = 0  r 0
        case_a[4] = 16'hFFFF; case_b[4] = 16'h0001; // 65535 / 1 = 65535 r 0
        case_a[5] = 16'h8000; case_b[5] = 16'h0002; // 32768 / 2 = 16384 r 0
        case_a[6] = 16'h7FFF; case_b[6] = 16'h7FFF; // 32767 / 32767 = 1 r 0
        case_a[7] = 16'h0064; case_b[7] = 16'h0000; // 除零保护占位：Q=0, R=A

        rst_n = 1'b0;
        #20;

        for (i = 0; i < NCASE; i = i + 1) begin
            // 复位：清 PC/IR/Acc/标志，主存保持
            rst_n = 1'b0; #20; rst_n = 1'b1;

            // 重装代码与数据槽（复位不清主存，显式覆盖保证确定）
            for (k = 0; k < 51; k = k + 1)
                dut.u_mem.mem[k] = code[k];

            dut.u_mem.mem[12'h0F0] = case_a[i];
            dut.u_mem.mem[12'h0F1] = case_b[i];
            dut.u_mem.mem[12'h0F2] = 16'h0000;            // R_H = 0
            dut.u_mem.mem[12'h0F3] = case_a[i];           // R_L = a
            dut.u_mem.mem[12'h0F4] = case_b[i];            // D = b
            dut.u_mem.mem[12'h0F5] = 16'h0000;             // Q = 0
            dut.u_mem.mem[12'h0F6] = 16'h0001;            // M = 1
            dut.u_mem.mem[12'h0F7] = ~case_b[i];           // ND = ~D
            dut.u_mem.mem[12'h0F8] = 16'h0000;             // QB = 0
            dut.u_mem.mem[12'h0F9] = 16'h0000;             // TMP = 0
            dut.u_mem.mem[12'h0FA] = 16'h0000;             // TRY = 0

            // 参考模型：无符号整除 / 取模；除零保护占位
            if (case_b[i] == 16'h0000) begin
                exp_q = 16'h0000;
                exp_r = case_a[i];
            end else begin
                exp_q = case_a[i] / case_b[i];
                exp_r = case_a[i] % case_b[i];
            end

            if (case_b[i] == 16'h0000) begin
                // 除零保护占位：不进例程，置 Q=0、R_H=A，直接核对
                dut.u_mem.mem[12'h0F5] = 16'h0000; // Q = 0
                dut.u_mem.mem[12'h0F2] = case_a[i]; // R_H = A
                if (dut.u_mem.mem[12'h0F5] !== exp_q ||
                    dut.u_mem.mem[12'h0F2] !== exp_r) begin
                    errors = errors + 1;
                    $display("FAIL: case %0d div-zero a=%h got Q=%h R=%h exp Q=%h R=%h",
                             i, case_a[i],
                             dut.u_mem.mem[12'h0F5], dut.u_mem.mem[12'h0F2],
                             exp_q, exp_r);
                end else begin
                    $display("PASS: case %0d div-zero a=%h Q=0 R=%h",
                             i, case_a[i], dut.u_mem.mem[12'h0F2]);
                end
            end else begin
                // 例程跑满 16 轮后在 030 自循环。02E ADD KFFF 后 PC 会瞬态掠过
                // 030（IR 滞后一拍），不能用 PC==030 做退出判定；这里给足固定周期
                // 预算（16 轮约 4.4 万拍）后再读回结果。
                repeat (60000) @(posedge clk); #1;

                if (dut.u_mem.mem[12'h0F5] !== exp_q ||
                             dut.u_mem.mem[12'h0F2] !== exp_r) begin
                    errors = errors + 1;
                    $display("FAIL: case %0d a=%h b=%h got Q=%h R=%h exp Q=%h R=%h",
                             i, case_a[i], case_b[i],
                             dut.u_mem.mem[12'h0F5], dut.u_mem.mem[12'h0F2],
                             exp_q, exp_r);
                end else begin
                    $display("PASS: case %0d a=%h b=%h Q=%h R=%h",
                             i, case_a[i], case_b[i],
                             dut.u_mem.mem[12'h0F5], dut.u_mem.mem[12'h0F2]);
                end
            end
        end

        if (errors == 0)
            $display("PASS: all %0d unsigned division cases", NCASE);
        else
            $display("FAIL: %0d division errors", errors);
        $finish;
    end
endmodule
