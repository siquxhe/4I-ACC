# 4I-ACC 综合回归报告（v0.7）

日期：2026-12-14　目标器件：Gowin GW1NZ-1（Tang Nano 1K，QFN48）

## 1. 工具链基线

| 工具 | 版本 | 用途 |
|---|---|---|
| yosys | 0.71+243 (f67048a5f) | 综合 `synth_gowin` |
| nextpnr-himbaechel | 0.11.1-163-g37888f6a | 布局布线 |
| gowin_pack (apycula) | 0.37.dev24+g924a00aff | 位流打包 |
| iverilog / vvp | 14.0 devel | 行为仿真 |
| verilator | 5.055 devel | 可综合性 lint |

器件参数：nextpnr `--device GW1NZ-LV1QN48C6/I5`；gowin_pack `-d GW1NZ-1`；1K 不加 family vopt。

## 2. 设计文件

| 模块 | 文件 | 工单 |
|---|---|---|
| 16 位加法器（B 端反相使能 inv_b，出 CF/V） | `rtl/adder16.v` | T1 |
| 立即数符号扩展 | `rtl/imm_extender.v` | T2 |
| 12 位 PC | `rtl/pc_reg.v` | T3 |
| 指令寄存器 | `rtl/ir_reg.v` | T4 |
| 状态标志 CF/N/Z/V | `rtl/flag_reg.v` | T5 |
| 累加器 + 四路 mux | `rtl/acc_reg.v` | T6 |
| 16 位桶形移位器 | `rtl/barrel_shifter16.v` | T7 |
| 单端口同步 RAM + 页译码 + init 载荷 | `rtl/mem_wrap.v` | T8 |
| 指令译码 | `rtl/decoder.v` | T9 |
| 控制 FSM（12 态） | `rtl/control_fsm.v` | T10 |
| 顶层集成 | `rtl/cpu_top.v` | T11 |
| 组合单元自检 | `tb/tb_units.v` | T12 |
| 时序寄存器自检 | `tb/tb_regs.v` | T12 |
| 主存页译码自检 | `tb/tb_mem.v` | T8 |
| 非法状态覆盖 | `tb/tb_illegal.v` | T10/T13 |
| 系统首验 | `tb/tb_cpu.v` | T13 |
| 有符号软件乘法自检 | `tb/tb_mul.v` | 路线 C |
| 有符号恢复余数除法自检 | `tb/tb_div.v` | 路线 B |

## 3. 仿真结果

| 测试台 | 结果 | 关键核对 |
|---|---|---|
| `tb_units.v` | PASS | 加法器 0/FFFF+1/8000+8000 与有符号溢出 V/N/Z（7FFF+1、8000+8000、FFFF+1）；`inv_b=1` 反相加法（0+~x、a+~b 再 +1=a−b）与 `inv_b=0` 回归；译码 `ADD~`/`ADD` 的 inv_b；立即数正/负扩展；移位 SHL/SHR/SAR、amt=0、amt=15、移出位；译码 LOADI 与非法组合 |
| `tb_regs.v` | PASS | PC 复位/自增/load/保持/回绕；IR load/保持/复位；CF/N/Z/V 加法写、保持、移位写（V 保持）与复位清零 |
| `tb_mem.v` | PASS | RAM 页读写往返；MMIO 页 0x100、保留页 0x200 写忽略、读返 0，RAM 内容不被破坏 |
| `tb_illegal.v` | PASS | 进入 ILLEGAL(11)；期间 `mem_we=0`、Acc/CF 保持、主存未被改写；随后回 FETCH |
| `tb_cpu.v` | PASS | 载荷由 `mem_wrap` initial 载入；LOADI 正/负立即数、STORE/LOAD 往返、ADD 无进位与置进位、SHL/SHR、JC 不命中与命中回 PC=0；mem[16]=2、mem[17]=0xFFFF、Acc=0x0000、CF=1 |
| `tb_mul.v` | PASS | 路线 C 有符号 16×16→32 软件乘法：32 位被乘数副本翻倍、高字符号扣减、反码槽预填；10 组用例（正×正/单负/双负/零/极值/最大平方）全过，例程见 `mul-routine.md` |
| `tb_div.v` | PASS | 路线 B 有符号 16÷16 恢复余数法：32 位余数对左移、试减 `R_H−D`、按补码符号 N 判够减（N 经 SHL1 outbit=din[15] 入 CF）、商位串行装配；核内入口判符号并条件求补得 `|a|/|b|`，出口按规则对 Q/R 求补（余数跟被除数）；16 组用例（7 无符号边界 + 单负/双负/零/极值有符号）全过，例程见 `div-routine.md` |

复现：

```bash
source /home/user/oss-cad-suite/activate.sh
for tb in units regs mem illegal cpu mul div; do
  iverilog -g2005 -o build/$tb.vvp rtl/*.v tb/tb_$tb.v && vvp build/$tb.vvp
done
```

## 4. 综合 / 布线 / 打包结果

| 资源 | 用量 | 总量 | 占比 |
|---|---|---|---|
| LUT（LUT1–LUT4） | 872 | 1152 | 76% |
| DFF | 64 | 864 | 7% |
| MUX2_LUT5–8 | 443 | — | — |
| BSRAM | 1 | 4 | 25% |
| RAM16SDP4（分布式） | 0 | 72 | 0% |

- 主存 256×16（4 Kbit）推断进 1 块 BSRAM，未占用分布式 RAM。
- 最高频率：`u_acc.clk` 26.18 MHz；**PASS @12 MHz**。加法器 B 端反相 mux 接入后，B 端路径增加一级选择逻辑，本轮未做时序优化；较 v0.6 的 42.39 MHz 下降，仍满足 12 MHz 目标。
- 位流：`build/cpu_top.fs`，679,932 字节，非 0。
- nextpnr：无 Unconstrained IO，`Program finished normally`。

复现：`bash docs/build.sh cpu_top`

## 5. 已知告警与遗留项（v1）

1. **顶层无外部观测口**：v1 仅 `clk/rst_n`，内部 PC/IR/Acc/CF/N/Z/V/状态用 `(* keep *)` 保留防剪枝；真实 LED/MMIO/调试总线引脚待外设工单落地。
2. **boot 载荷已固化**：12 字 boot 序列 + 4 字常驻常数写入 B-SRAM 初始化载荷（`mem_wrap` initial，见 `boot-image.md`）；上板掉电自动加载仍依赖内部 Flash 配置模式（MODE[2:0]=000），JTAG SRAM 下载掉电丢失。
3. **MMIO 页行为占位**：0x100–0x17F 与保留页 v1 读返 0、写忽略；LED/按键/UART/定时器译码留待外设工单。verilator 对未用地址高位报 WIDTHTRUNC/UNUSEDSIGNAL，属预期。
4. **分支条件预留**：N/Z/V 已锁存，但 2-bit opcode 已满，v1 未开"按 N/Z 分支"；有符号条件仍按 ISA §8 软件合成，v2 扩 opcode 或折叠端子后接入（见 `flags-spec.md` §7）。
5. **Acc 复位值**：规格为不定义；v1 RTL 复位置 0 仅为仿真确定性，后续按规格确认。
6. 预留端子：`acc_src=03`、`stype=10/11`（旋转环绕）未实现。

## 6. 修订记录

| 版本 | 日期 | 内容 |
|---|---|---|
| v0.1 | 2026-12-13 | 首版回归：仿真双 PASS，资源/频率/位流归档，遗留项列明 |
| v0.2 | 2026-12-13 | 补 PC/IR/CF 自检、主存页译码、ILLEGAL 状态与移位边界覆盖；RAM 上电清零；资源 LUT4 901/1152、Fmax 43.45 MHz |
| v0.3 | 2026-12-13 | 方案 B 落地 N/Z/V 标志：加法器出溢出位、标志寄存器四路写、FSM 分组使能；补溢出/零/负自检；资源 LUT4 918/1152、DFF 64/864、Fmax 42.39 MHz |
| v0.4 | 2026-12-13 | boot 程序与常驻常数固化进 B-SRAM 初始化载荷；系统/调试测试台去掉手动灌程序，改由 initial 载入并核对；资源不变（LUT4 918/1152、DFF 64/864、Fmax 42.39 MHz） |
| v0.5 | 2026-12-13 | 路线 C 有符号软件乘法自检台 `tb_mul.v`（10 组用例 PASS）；未改 RTL，资源/频率/位流基线不变；例程说明见 `mul-routine.md` |
| v0.6 | 2026-12-13 | 无符号恢复余数除法自检台 `tb_div.v`（8 组用例 PASS）；未改 RTL，资源/频率/位流基线不变；够减按补码符号 N 判断（SHL1 取符号位入 CF），例程说明见 `div-routine.md` |
| v0.7 | 2026-12-14 | 路线 B：加法器 B 端反相使能 `inv_b`（`ADD~`，IR[12]），decoder/cpu_top 接线；核内有符号除法例程 `tb_div.v`（16 组用例 PASS）；DFF 64/864、LUT1–LUT4 872/1152、BSRAM 1/4，Fmax 26.18 MHz（PASS @12 MHz），位流 679,932 字节 |
