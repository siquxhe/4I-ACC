`timescale 1ns/1ps
// 路线 C 有符号 16x16->32 软件乘法自检（测试台例程，不动 boot 载荷）。
//
// 路线 C：Acc 保持 16 位，32 位乘积落内存对 P_LO/P_HI；无 SUB/NOT 硬件，
// 求补所需 ~a/~b 由测试台在入口预存进反码槽（方案 A），CPU 只做：
//   无符号俄罗斯农民乘法 + 高字符号扣减
//   S_hi = U_hi - (a<0?u(b):0) - (b<0?u(a):0)
//   减法 t-y = t + ~y + 1，~y 取自预存反码槽。
//
// 翻倍被乘数必须按 32 位维护：BC_HI:BC_LO 逐轮带进位左移，移出的高半字
// 累加进 P_HI；进位位经 TMP 槽暂存（移位器无旋转/位插入，CF 不能穿过
// 下一次 SHL 保留）。
//
// 槽位（0x0E4-0xEE）：
//   0xE4 A      操作数 a（原始 16 位图案）
//   0xE5 B      操作数 b（原始 16 位图案）
//   0xE6 P_LO   乘积低字
//   0xE7 P_HI   乘积高字
//   0xE8 AC     A 副本（逐轮折半）
//   0xE9 BC_LO  被乘数副本低 16 位
//   0xEA BC_HI  被乘数副本高 16 位
//   0xEB M      轮次掩码（初值 1，逐轮 SHL，第 16 轮溢出置 CF 退出）
//   0xEC NA     ~a（测试台预填）
//   0xED NB     ~b（测试台预填）
//   0xEE TMP    翻倍进位暂存
// 常驻常数沿用 boot 载荷：0xE0=0x8000，0xE1=0xFFFF，0xE2=1，0xE3=0。
//
// 指令编码：LOAD x=0x0000|x；STORE x=0x2000|x；LOADI k=0x1000|k[11:0]；
//           ADD x=0x4000|x；JC t=0x8000|t；SHL n=0xC000|(n<<7)；
//           SHR n=0xE000|(n<<7)；SAR n=0xF800|(n<<7)。
// 无条件 JMP = LOAD 0x8000; ADD 0xFFFF; JC t。
module tb_mul;
    reg clk   = 1'b0;
    reg rst_n = 1'b0;

    always #10 clk = ~clk;

    cpu_top dut(.clk(clk), .rst_n(rst_n));

    // 机器码（0x000-0x048，73 字）
    reg [15:0] code [0:72];

    // 用例：a, b（16 位补码图案）
    localparam integer NCASE = 10;
    reg [15:0] case_a [0:9];
    reg [15:0] case_b [0:9];

    integer errors = 0;
    integer i, k;
    integer watchdog;

    reg [31:0] exp32;
    reg [15:0] exp_lo, exp_hi;

    initial begin
        // --- 代码清单 ---
        code[12'h000] = 16'h00E8; // LOAD  AC
        code[12'h001] = 16'hE080; // SHR   1
        code[12'h002] = 16'h20E8; // STORE AC
        code[12'h003] = 16'h8007; // JC    ADD_P
        code[12'h004] = 16'h00E0; // LOAD  K8000   (JMP DBL)
        code[12'h005] = 16'h40E1; // ADD   KFFF
        code[12'h006] = 16'h8014; // JC    DBL
        code[12'h007] = 16'h00E6; // LOAD  P_LO
        code[12'h008] = 16'h40E9; // ADD   BC_LO
        code[12'h009] = 16'h20E6; // STORE P_LO
        code[12'h00A] = 16'h800E; // JC    HI_CARRY
        code[12'h00B] = 16'h00E0; // LOAD  K8000   (JMP HI_ADDHI)
        code[12'h00C] = 16'h40E1; // ADD   KFFF
        code[12'h00D] = 16'h8011; // JC    HI_ADDHI
        code[12'h00E] = 16'h00E7; // LOAD  P_HI
        code[12'h00F] = 16'h40E2; // ADD   K1
        code[12'h010] = 16'h20E7; // STORE P_HI
        code[12'h011] = 16'h00E7; // LOAD  P_HI
        code[12'h012] = 16'h40EA; // ADD   BC_HI
        code[12'h013] = 16'h20E7; // STORE P_HI
        code[12'h014] = 16'h00E9; // LOAD  BC_LO
        code[12'h015] = 16'hC080; // SHL   1
        code[12'h016] = 16'h20E9; // STORE BC_LO
        code[12'h017] = 16'h801D; // JC    TMP1
        code[12'h018] = 16'h1000; // LOADI 0
        code[12'h019] = 16'h20EE; // STORE TMP
        code[12'h01A] = 16'h00E0; // LOAD  K8000   (JMP SH_HI)
        code[12'h01B] = 16'h40E1; // ADD   KFFF
        code[12'h01C] = 16'h801F; // JC    SH_HI
        code[12'h01D] = 16'h1001; // LOADI 1
        code[12'h01E] = 16'h20EE; // STORE TMP
        code[12'h01F] = 16'h00EA; // LOAD  BC_HI
        code[12'h020] = 16'hC080; // SHL   1
        code[12'h021] = 16'h20EA; // STORE BC_HI
        code[12'h022] = 16'h00EA; // LOAD  BC_HI
        code[12'h023] = 16'h40EE; // ADD   TMP
        code[12'h024] = 16'h20EA; // STORE BC_HI
        code[12'h025] = 16'h00EB; // LOAD  M
        code[12'h026] = 16'hC080; // SHL   1
        code[12'h027] = 16'h20EB; // STORE M
        code[12'h028] = 16'h802C; // JC    EXIT
        code[12'h029] = 16'h00E0; // LOAD  K8000   (JMP LOOP)
        code[12'h02A] = 16'h40E1; // ADD   KFFF
        code[12'h02B] = 16'h8000; // JC    LOOP
        code[12'h02C] = 16'h00E4; // LOAD  A       ; 判 a<0
        code[12'h02D] = 16'hEF80; // SAR   15
        code[12'h02E] = 16'h40E1; // ADD   KFFF    ; CF=1 当且仅当为负
        code[12'h02F] = 16'h8033; // JC    SUB_B
        code[12'h030] = 16'h00E0; // LOAD  K8000   (JMP TEST_B)
        code[12'h031] = 16'h40E1; // ADD   KFFF
        code[12'h032] = 16'h8039; // JC    TEST_B
        code[12'h033] = 16'h00E7; // LOAD  P_HI
        code[12'h034] = 16'h40ED; // ADD   NB      ; ~b
        code[12'h035] = 16'h20E7; // STORE P_HI
        code[12'h036] = 16'h00E7; // LOAD  P_HI
        code[12'h037] = 16'h40E2; // ADD   K1
        code[12'h038] = 16'h20E7; // STORE P_HI
        code[12'h039] = 16'h00E5; // LOAD  B       ; 判 b<0
        code[12'h03A] = 16'hEF80; // SAR   15
        code[12'h03B] = 16'h40E1; // ADD   KFFF
        code[12'h03C] = 16'h8040; // JC    SUB_A
        code[12'h03D] = 16'h00E0; // LOAD  K8000   (JMP DONE)
        code[12'h03E] = 16'h40E1; // ADD   KFFF
        code[12'h03F] = 16'h8046; // JC    DONE
        code[12'h040] = 16'h00E7; // LOAD  P_HI
        code[12'h041] = 16'h40EC; // ADD   NA      ; ~a
        code[12'h042] = 16'h20E7; // STORE P_HI
        code[12'h043] = 16'h00E7; // LOAD  P_HI
        code[12'h044] = 16'h40E2; // ADD   K1
        code[12'h045] = 16'h20E7; // STORE P_HI
        code[12'h046] = 16'h00E0; // LOAD  K8000   (DONE 自循环)
        code[12'h047] = 16'h40E1; // ADD   KFFF
        code[12'h048] = 16'h8046; // JC    DONE

        // --- 用例 ---
        case_a[0]  = 16'h0007; case_b[0]  = 16'h0009;  //    7 *    9 = 63
        case_a[1]  = 16'hFFFF; case_b[1]  = 16'hFFFF;  //   -1 *   -1 = 1
        case_a[2]  = 16'hFFFF; case_b[2]  = 16'h0005;  //   -1 *    5 = -5
        case_a[3]  = 16'h8000; case_b[3]  = 16'hFFFE;  //  -32768 * -2 = 65536
        case_a[4]  = 16'h7FFF; case_b[4]  = 16'h0002;  //  32767 * 2 = 65534
        case_a[5]  = 16'h0000; case_b[5]  = 16'h0064;  //    0 * 100 = 0
        case_a[6]  = 16'hFF9C; case_b[6]  = 16'hFFFD;  //  -100 * -3 = 300
        case_a[7]  = 16'hFF9C; case_b[7]  = 16'h0007;  //  -100 * 7 = -700
        case_a[8]  = 16'h7FFF; case_b[8]  = 16'h7FFF;  //  32767^2
        case_a[9]  = 16'h8000; case_b[9]  = 16'h7FFF;  //  -32768 * 32767

        rst_n = 1'b0;
        #20;

        for (i = 0; i < NCASE; i = i + 1) begin
            // 复位：清 PC/IR/Acc/标志，主存保持
            rst_n = 1'b0; #20; rst_n = 1'b1;

            // 重装代码与数据槽（复位不清主存，显式覆盖保证确定）
            for (k = 0; k < 73; k = k + 1)
                dut.u_mem.mem[k] = code[k];

            dut.u_mem.mem[12'h0E4] = case_a[i];
            dut.u_mem.mem[12'h0E5] = case_b[i];
            dut.u_mem.mem[12'h0E8] = case_a[i];   // AC = a
            dut.u_mem.mem[12'h0E9] = case_b[i];  // BC_LO = b
            dut.u_mem.mem[12'h0EA] = 16'h0000;   // BC_HI = 0
            dut.u_mem.mem[12'h0E6] = 16'h0000;    // P_LO = 0
            dut.u_mem.mem[12'h0E7] = 16'h0000;    // P_HI = 0
            dut.u_mem.mem[12'h0EB] = 16'h0001;    // M = 1
            dut.u_mem.mem[12'hEC]  = ~case_a[i];  // NA = ~a
            dut.u_mem.mem[12'hED]  = ~case_b[i];  // NB = ~b
            dut.u_mem.mem[12'hEE]  = 16'h0000;    // TMP = 0

            // 期望：32 位有符号乘积
            exp32  = $signed(case_a[i]) * $signed(case_b[i]);
            exp_lo = exp32[15:0];
            exp_hi = exp32[31:16];

            // 跑到 DONE 自循环（PC=0x046），看门狗兜底。
            // PC 进入 046 时上一条修正 STORE 的 M_WR 可能尚未提交，补稳定周期再读数。
            watchdog = 0;
            while (dut.u_pc.q !== 12'h046 && watchdog < 8000) begin
                @(posedge clk); #1;
                watchdog = watchdog + 1;
            end
            repeat (12) @(posedge clk); #1;

            if (watchdog >= 8000) begin
                errors = errors + 1;
                $display("FAIL: case %0d timeout (a=%h b=%h)", i, case_a[i], case_b[i]);
            end else begin
                if (dut.u_mem.mem[12'h0E6] !== exp_lo ||
                    dut.u_mem.mem[12'h0E7] !== exp_hi) begin
                    errors = errors + 1;
                    $display("FAIL: case %0d a=%h b=%h got=%h%h exp=%h%h",
                             i, case_a[i], case_b[i],
                             dut.u_mem.mem[12'h0E7], dut.u_mem.mem[12'h0E6],
                             exp_hi, exp_lo);
                end else begin
                    $display("PASS: case %0d a=%h b=%h = %h%h",
                             i, case_a[i], case_b[i],
                             dut.u_mem.mem[12'h0E7], dut.u_mem.mem[12'h0E6]);
                end
            end
        end

        if (errors == 0)
            $display("PASS: all %0d signed multiply cases", NCASE);
        else
            $display("FAIL: %0d multiply errors", errors);
        $finish;
    end
endmodule
