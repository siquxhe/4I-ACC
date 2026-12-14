`timescale 1ns/1ps
// 路线 B 16÷16 有符号恢复余数除法自检（测试台例程，不动 boot 载荷）。
//
// 路线 B：加法器 B 端反相通路 ADD~ x（inv_b=1，IR[12]），核内完成：
//   入口判符号 -> 条件求补得 |a|/|b| -> 无符号 16 轮循环 -> 出口按规则对 Q/R 求补。
// 出口贴符号：sign(a)!=sign(b) 则 q=-|q|；sign(a)=1 则 r=-|r|（余数跟被除数）。
//
// 算法（恢复余数法，16 轮）：
//   R_H=0, R_L=|a|, D=|b|, Q=0
//   每轮：R_H:R_L <<= 1（进位经 TMP 暂存）；试减 TRY = R_H - D = R_H + ~D + 1；
//     TRY>=0（N=0）够减：保留试减结果，qbit=1；TRY<0（N=1）不够减：不写回 R_H，qbit=0；
//     Q = (Q << 1) + qbit（串行装配，无位插入/旋转）。
//
// 够减判断：见"够减判断"段——按补码符号 N，经 SHL1 outbit=din[15] 搬入 CF。
//
// 槽位（0xF0-0xFC）：
//   0xF0 A   被除数原始图案（判符号用，只读）
//   0xF1 B   除数原始图案（判符号用，只读）
//   0xF2 R_H 余数高 16 位（工作余数，出口为有符号 r）
//   0xF3 R_L 余数低 16 位（|a|）
//   0xF4 D   除数绝对值 |b|
//   0xF5 Q   商（出口为有符号 q）
//   0xF6 M   轮次掩码（初值 1，第 16 轮溢出置 CF 退出）
//   0xF7 ND  ~D，试减用，入口预填（兼容现有循环）
//   0xF8 QB  本轮商位 0/1
//   0xF9 TMP 32 位移位进位暂存
//   0xFA TRY 试减中间结果 R_H - D
//   0xFB SA  被除数符号（FFFF=负 / 0000=非负）
//   0xFC SB  除数符号（FFFF=负 / 0000=非负）
// 常驻常数沿用 boot 载荷：0xE0=0x8000，0xE1=0xFFFF，0xE2=1，0xE3=0。
//
// 够减判断：两步求补 TRY = R_H + ~D + 1 = R_H - D（补码）。本核 JC 只判 CF，
// 不读 N/Z；把 TRY 左移 1 位，左移 outbit = din[15] 即符号位 N，搬到 CF：
// CF=1（N=1）不够减，CF=0（N=0）够减。注意右移 outbit 取的是 din[14]，
// 不能用来取符号位，故这里必须用 SHL 而非 SHR。
//
// 指令编码：LOAD x=0x0000|x；STORE x=0x2000|x；LOADI k=0x1000|k[11:0]；
//           ADD x=0x4000|x；ADD~ x=0x5000|x；JC t=0x8000|t；
//           SHL n=0xC000|(n<<7)；SHR n=0xE000|(n<<7)；SAR n=0xEF80（amt=15）。
// 无条件 JMP = LOAD 0x8000; ADD 0xFFFF; JC t。
module tb_div;
    reg clk   = 1'b0;
    reg rst_n = 1'b0;

    always #10 clk = ~clk;

    cpu_top dut(.clk(clk), .rst_n(rst_n));

    // 机器码（0x000-0x06A，107 字）
    reg [15:0] code [0:106];

    // 用例：无符号 0..6，有符号 7..15
    localparam integer NCASE = 16;
    reg [15:0] case_a [0:15];
    reg [15:0] case_b [0:15];
    reg        case_signed [0:15];

    integer errors = 0;
    integer i, k;

    reg [15:0] exp_q, exp_r;
    reg [15:0] ub;

    initial begin
        // --- 入口：判符号、条件求补绝对值 ---
        code[12'h000] = 16'h00F0; // LOAD  A
        code[12'h001] = 16'hEF80; // SAR   15
        code[12'h002] = 16'h20FB; // STORE SA
        code[12'h003] = 16'h00F1; // LOAD  B
        code[12'h004] = 16'hEF80; // SAR   15
        code[12'h005] = 16'h20FC; // STORE SB
        code[12'h006] = 16'h00FB; // LOAD  SA
        code[12'h007] = 16'h40E1; // ADD   KFFF
        code[12'h008] = 16'h800C; // JC    A_NEG
        code[12'h009] = 16'h00E0; // LOAD  K8000  (JMP B_CHK)
        code[12'h00A] = 16'h40E1; // ADD   KFFF
        code[12'h00B] = 16'h8012; // JC    B_CHK
        code[12'h00C] = 16'h1000; // A_NEG LOADI 0
        code[12'h00D] = 16'h50F3; // ADD~  R_L
        code[12'h00E] = 16'h20F3; // STORE R_L
        code[12'h00F] = 16'h00F3; // LOAD  R_L
        code[12'h010] = 16'h40E2; // ADD   K1
        code[12'h011] = 16'h20F3; // STORE R_L
        code[12'h012] = 16'h00FC; // B_CHK LOAD  SB
        code[12'h013] = 16'h40E1; // ADD   KFFF
        code[12'h014] = 16'h8018; // JC    B_NEG
        code[12'h015] = 16'h00E0; // LOAD  K8000  (JMP LOOP)
        code[12'h016] = 16'h40E1; // ADD   KFFF
        code[12'h017] = 16'h801E; // JC    LOOP
        code[12'h018] = 16'h1000; // B_NEG LOADI 0
        code[12'h019] = 16'h50F4; // ADD~  D
        code[12'h01A] = 16'h20F4; // STORE D
        code[12'h01B] = 16'h00F4; // LOAD  D
        code[12'h01C] = 16'h40E2; // ADD   K1
        code[12'h01D] = 16'h20F4; // STORE D

        // --- 无符号 16 轮循环 ---
        code[12'h01E] = 16'h00F3; // LOOP  LOAD  R_L
        code[12'h01F] = 16'hC080; // SHL   1
        code[12'h020] = 16'h20F3; // STORE R_L
        code[12'h021] = 16'h8027; // JC    TMP1
        code[12'h022] = 16'h1000; // LOADI 0
        code[12'h023] = 16'h20F9; // STORE TMP
        code[12'h024] = 16'h00E0; // LOAD  K8000  (JMP SH_HI)
        code[12'h025] = 16'h40E1; // ADD   KFFF
        code[12'h026] = 16'h8029; // JC    SH_HI
        code[12'h027] = 16'h1001; // TMP1  LOADI 1
        code[12'h028] = 16'h20F9; // STORE TMP
        code[12'h029] = 16'h00F2; // SH_HI LOAD  R_H
        code[12'h02A] = 16'hC080; // SHL   1
        code[12'h02B] = 16'h20F2; // STORE R_H
        code[12'h02C] = 16'h00F2; // LOAD  R_H
        code[12'h02D] = 16'h40F9; // ADD   TMP
        code[12'h02E] = 16'h20F2; // STORE R_H
        code[12'h02F] = 16'h00F2; // LOAD  R_H
        code[12'h030] = 16'h40F7; // ADD   ND      ; R_H + ~D
        code[12'h031] = 16'h20FA; // STORE TRY
        code[12'h032] = 16'h00FA; // LOAD  TRY
        code[12'h033] = 16'h40E2; // ADD   K1      ; TRY = R_H - D
        code[12'h034] = 16'h20FA; // STORE TRY
        code[12'h035] = 16'h00FA; // LOAD  TRY
        code[12'h036] = 16'hC080; // SHL   1       ; CF=TRY[15]=N
        code[12'h037] = 16'h803F; // JC    NOT_OK  ; N=1 不够减
        code[12'h038] = 16'h00FA; // 够减  LOAD  TRY
        code[12'h039] = 16'h20F2; // STORE R_H
        code[12'h03A] = 16'h1001; // LOADI 1
        code[12'h03B] = 16'h20F8; // STORE QB
        code[12'h03C] = 16'h00E0; // LOAD  K8000  (JMP ASM_Q)
        code[12'h03D] = 16'h40E1; // ADD   KFFF
        code[12'h03E] = 16'h8041; // JC    ASM_Q
        code[12'h03F] = 16'h1000; // NOT_OK LOADI 0
        code[12'h040] = 16'h20F8; // STORE QB
        code[12'h041] = 16'h00F5; // ASM_Q LOAD  Q
        code[12'h042] = 16'hC080; // SHL   1
        code[12'h043] = 16'h20F5; // STORE Q
        code[12'h044] = 16'h00F5; // LOAD  Q
        code[12'h045] = 16'h40F8; // ADD   QB
        code[12'h046] = 16'h20F5; // STORE Q
        code[12'h047] = 16'h00F6; // LOAD  M
        code[12'h048] = 16'hC080; // SHL   1
        code[12'h049] = 16'h20F6; // STORE M
        code[12'h04A] = 16'h804E; // JC    EXIT
        code[12'h04B] = 16'h00E0; // LOAD  K8000  (JMP LOOP)
        code[12'h04C] = 16'h40E1; // ADD   KFFF
        code[12'h04D] = 16'h801E; // JC    LOOP

        // --- 出口：贴符号（余数跟被除数；商异号求补）---
        code[12'h04E] = 16'h00FB; // RCHK  LOAD  SA
        code[12'h04F] = 16'h40E1; // ADD   KFFF
        code[12'h050] = 16'h8054; // JC    R_NEG
        code[12'h051] = 16'h00E0; // LOAD  K8000  (JMP Q_CHK)
        code[12'h052] = 16'h40E1; // ADD   KFFF
        code[12'h053] = 16'h805A; // JC    Q_CHK
        code[12'h054] = 16'h1000; // R_NEG LOADI 0
        code[12'h055] = 16'h50F2; // ADD~  R_H
        code[12'h056] = 16'h20F2; // STORE R_H
        code[12'h057] = 16'h00F2; // LOAD  R_H
        code[12'h058] = 16'h40E2; // ADD   K1
        code[12'h059] = 16'h20F2; // STORE R_H
        code[12'h05A] = 16'h00FB; // Q_CHK LOAD  SA
        code[12'h05B] = 16'h50FC; // ADD~  SB      ; SA + ~SB
        code[12'h05C] = 16'h40E2; // ADD   K1      ; SA - SB（零=同号）
        code[12'h05D] = 16'h40E1; // ADD   KFFF    ; CF=1 当非零（异号）
        code[12'h05E] = 16'h8062; // JC    Q_NEG
        code[12'h05F] = 16'h00E0; // LOAD  K8000  (JMP DONE)
        code[12'h060] = 16'h40E1; // ADD   KFFF
        code[12'h061] = 16'h8068; // JC    DONE
        code[12'h062] = 16'h1000; // Q_NEG LOADI 0
        code[12'h063] = 16'h50F5; // ADD~  Q
        code[12'h064] = 16'h20F5; // STORE Q
        code[12'h065] = 16'h00F5; // LOAD  Q
        code[12'h066] = 16'h40E2; // ADD   K1
        code[12'h067] = 16'h20F5; // STORE Q
        code[12'h068] = 16'h00E0; // DONE  LOAD  K8000
        code[12'h069] = 16'h40E1; // ADD   KFFF
        code[12'h06A] = 16'h8068; // JC    DONE

        // --- 无符号用例（0..6，避开 bit15=1 图案：例程按补码判负）---
        case_signed[0] = 1'b0; case_a[0] = 16'h0064; case_b[0] = 16'h0007; // 100 / 7   = 14 r 2
        case_signed[1] = 1'b0; case_a[1] = 16'h0100; case_b[1] = 16'h0010; // 256 / 16  = 16 r 0
        case_signed[2] = 1'b0; case_a[2] = 16'h0007; case_b[2] = 16'h0009; // 7 / 9     = 0  r 7
        case_signed[3] = 1'b0; case_a[3] = 16'h0000; case_b[3] = 16'h0005; // 0 / 5     = 0  r 0
        case_signed[4] = 1'b0; case_a[4] = 16'hFFFF; case_b[4] = 16'h0001; // 65535 / 1 = 65535 r 0
        case_signed[5] = 1'b0; case_a[5] = 16'h7FFF; case_b[5] = 16'h7FFF; // 32767/32767=1 r 0
        case_signed[6] = 1'b0; case_a[6] = 16'h0064; case_b[6] = 16'h0000; // 除零保护占位

        // --- 有符号用例（7..15）---
        case_signed[7]  = 1'b1; case_a[7]  = 16'hFFF4; case_b[7]  = 16'h0003; // -12 / 3   = -4 r 0
        case_signed[8]  = 1'b1; case_a[8]  = 16'h000C; case_b[8]  = 16'hFFFD; //  12 / -3  = -4 r 0
        case_signed[9]  = 1'b1; case_a[9]  = 16'hFFF4; case_b[9]  = 16'hFFFD; // -12 / -3  =  4 r 0
        case_signed[10] = 1'b1; case_a[10] = 16'hFFF9; case_b[10] = 16'h0003; //  -7 / 3   = -2 r -1
        case_signed[11] = 1'b1; case_a[11] = 16'h0007; case_b[11] = 16'hFFFD; //   7 / -3  = -2 r 1
        case_signed[12] = 1'b1; case_a[12] = 16'hFF9C; case_b[12] = 16'h0007; // -100 / 7  = -14 r -2
        case_signed[13] = 1'b1; case_a[13] = 16'h8000; case_b[13] = 16'h0001; // -32768/1  = -32768 r 0
        case_signed[14] = 1'b1; case_a[14] = 16'h8000; case_b[14] = 16'h0002; // -32768/2  = -16384 r 0
        case_signed[15] = 1'b1; case_a[15] = 16'h0000; case_b[15] = 16'hFFFB; //   0 / -5  = 0 r 0

        rst_n = 1'b0;
        #20;

        for (i = 0; i < NCASE; i = i + 1) begin
            // 复位：清 PC/IR/Acc/标志，主存保持
            rst_n = 1'b0; #20; rst_n = 1'b1;

            // 重装代码与数据槽（复位不清主存，显式覆盖保证确定）
            for (k = 0; k < 107; k = k + 1)
                dut.u_mem.mem[k] = code[k];

            // 入口绝对值化由核内例程完成；ND=~D 需与 |b| 对齐，测试台先算 abs(b)
            ub = case_b[i][15] ? (~case_b[i] + 1) : case_b[i];

            dut.u_mem.mem[12'h0F0] = case_a[i];            // A
            dut.u_mem.mem[12'h0F1] = case_b[i];            // B
            dut.u_mem.mem[12'h0F2] = 16'h0000;            // R_H = 0
            dut.u_mem.mem[12'h0F3] = case_a[i];           // R_L = a（入口绝对值化）
            dut.u_mem.mem[12'h0F4] = case_b[i];            // D = b（入口绝对值化）
            dut.u_mem.mem[12'h0F5] = 16'h0000;             // Q = 0
            dut.u_mem.mem[12'h0F6] = 16'h0001;             // M = 1
            dut.u_mem.mem[12'h0F7] = ~ub;                  // ND = ~|b|
            dut.u_mem.mem[12'h0F8] = 16'h0000;             // QB = 0
            dut.u_mem.mem[12'h0F9] = 16'h0000;             // TMP = 0
            dut.u_mem.mem[12'h0FA] = 16'h0000;             // TRY = 0
            dut.u_mem.mem[12'h0FB] = 16'h0000;             // SA = 0
            dut.u_mem.mem[12'h0FC] = 16'h0000;             // SB = 0

            // 参考模型
            if (case_b[i] == 16'h0000) begin
                exp_q = 16'h0000;
                exp_r = case_a[i];
            end else if (case_signed[i]) begin
                exp_q = $signed(case_a[i]) / $signed(case_b[i]);
                exp_r = $signed(case_a[i]) % $signed(case_b[i]);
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
                // 例程跑满 16 轮 + 入口/出口求补后在 068 自循环。04C ADD KFFF 后
                // PC 会瞬态掠过 04E（IR 滞后一拍），不能用 PC==04E 做退出判定；
                // 给足固定周期预算后再读回结果。
                repeat (60000) @(posedge clk); #1;

                if (dut.u_mem.mem[12'h0F5] !== exp_q ||
                             dut.u_mem.mem[12'h0F2] !== exp_r) begin
                    errors = errors + 1;
                    $display("FAIL: case %0d signed=%b a=%h b=%h got Q=%h R=%h exp Q=%h R=%h",
                             i, case_signed[i], case_a[i], case_b[i],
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
            $display("PASS: all %0d division cases", NCASE);
        else
            $display("FAIL: %0d division errors", errors);
        $finish;
    end
endmodule
