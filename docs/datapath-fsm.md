# 4I-ACC 数据通路与 FSM 划分（v0.1）

配套 `isa-spec.md`。本文给出端子使能信号、FSM 状态与转移、周期账和首验清单。

## 1. 数据通路端子

| 端子 | 宽度 | 说明 |
|---|---|---|
| PC | 12 bit | 程序计数器，自增 / 目标载入 |
| IR | 16 bit | 指令锁存 |
| Acc | 16 bit | 累加器，输入经 `acc_src` mux |
| CF | 1 bit | 进位/移出位，两路写源：加法器 cout、移位器 out-bit |
| 主存端口 | 16 bit 数据 / 12 bit 地址 | 单端口，读数据 / 写数据 / 写使能 |
| 加法器 | 16 bit | A=Acc，B=mem_rdata（`inv_b=1` 时 B 端取反），cout→CF |
| 桶形移位器 | 16 bit | 输入 Acc，控制 dir/type/amt，out-bit→CF |
| 立即数扩展 | 16 bit | 12 位符号扩展 |

## 2. 使能信号表

| 使能信号 | 端子动作 | 产生条件 | 源 / 选择 |
|---|---|---|---|
| `pc_inc` | PC ← PC+1 | FETCH 周期 | 增量器 |
| `pc_load` | PC ← IR.target | `S_JC` 且 CF=1 | 跳转立即数 |
| `ir_load` | IR ← mem_rdata | `S_DECODE` | 主存读出 |
| `acc_load` | Acc ← acc_src | M_IMM / M_RD2 / ADD2 / SHIFT | 见 `acc_src` |
| `acc_src[1:0]` | 00=mem_rdata，01=符号扩展立即数，10=加法器结果，11=移位器结果 | 随当前状态选择 | 编码 03 预留 |
| `add_we` | CF/N/Z/V ← 加法器结果（cout、N=sum[15]、Z=零、V=溢出） | `ADD2` | 加法器 |
| `inv_b` | B 端反相选择：`b_eff = inv_b ? ~mem_rdata : mem_rdata` | 纯组合，decoder 取 `IR[12]`（ADD） | 加法器 B 端 |
| `shift_we` | CF/N/Z ← 移位器结果（移出位、N=dout[15]、Z=零）；V 保持 | `SHIFT` | 移位器 |
| `mem_we` | Mem[addr] ← Acc | `M_WR` | 写数据固定 = Acc |
| `mem_addr_sel` | 0=PC（取指），1=IR.addr（操作数） | 取指态 vs 执行态 | — |

约束：使能信号在状态边界寄存一拍，避免组合毛刺打到寄存器使能端。

## 3. 字段译码

- OP：`IR[15:14]`
- MOVE：`dir=IR[13]`，`imm=IR[12]`，`data=IR[11:0]`
- ADD：`inv_b=IR[12]`，`addr=IR[11:0]`（`IR[13]` 保留 0）
- JC：`target=IR[13:0]`（高 2 位译码忽略）
- SHIFT：`sdir=IR[13]`，`stype=IR[12:11]`，`amt=IR[10:7]`

## 4. FSM 状态与转移

非流水线；B-SRAM 同步读，地址/使能打一拍、数据下一拍出，故取指与操作数读拆成请求态 + 捕获态。

| 状态 | 周期动作 | 下一状态 |
|---|---|---|
| `RESET` | PC=0，CF=0，IR=0 | FETCH |
| `FETCH` | `mem_addr_sel=0`，发读请求 @PC，`pc_inc` | DECODE |
| `DECODE` | `ir_load` 锁存 mem_rdata，译码 OP/字段 | 按译码路由 |
| `M_IMM` | `acc_src=01`，Acc ← 符号扩展 data；CF 保持 | FETCH |
| `M_RD1` | `mem_addr_sel=1`，发读请求 @IR.addr | M_RD2 |
| `M_RD2` | `acc_src=00`，Acc ← mem_rdata；CF 保持 | FETCH |
| `M_WR` | `mem_we=1`，Mem[IR.addr] ← Acc；CF 保持 | FETCH |
| `ADD1` | 发读请求 @IR.addr | ADD2 |
| `ADD2` | `acc_src=10`，Acc ← Acc + (`inv_b ? ~mem_rdata : mem_rdata`)，`add_we` 写 CF/N/Z/V | FETCH |
| `JC` | CF=1 则 `pc_load`；否则保持已自增 PC | FETCH |
| `SHIFT` | `acc_src=11`，Acc ← 移位器，`shift_we` 写 CF/N/Z（V 保持） | FETCH |
| `ILLEGAL` | v1 按 NOP，预留 trap 入口 | FETCH |

**DECODE 路由**：

- MOVE：`imm=1` → M_IMM；`dir=0,imm=0` → M_RD1；`dir=1,imm=0` → M_WR；`dir=1,imm=1` → ILLEGAL
- ADD → ADD1；JC → JC；SHIFT → SHIFT

## 5. 周期账（含两拍取指）

| 指令 | 执行态周期 | 备注 |
|---|---|---|
| LOADI | 1 | 不访存 |
| LOAD | 2 | 请求 + 捕获 |
| STORE | 1 | 单周期写 |
| ADD | 2 | 请求 + 加 |
| JC | 1 | 不命中只回绕 |
| SHIFT | 1 | 组合移位 + 寄存回 Acc |

## 6. RTL 实现约束

- 内部数据通路用两条单向总线（Mem→Acc、Acc→Mem）加 mux，不做内部 inout 双向总线。
- 主存单端口：取指读与操作数访问分时进行，不在同一周期并发。
- 地址译码：`addr[8]=1` 选 MMIO 页；保留区间不产生 `mem_we`。
- 复位值：PC=0，CF=0，IR=0，Acc 不定义（由首条 LOADI/LOAD 写入）；主存 B-SRAM 不随复位重载，init 载荷跨复位保持。
- 状态编码：v1 用 4 位二进制；11 个状态编码余量充足。

## 7. v2 优化预留

- DECODE 周期提前发出 ADD/LOAD 的操作数读请求，合并一个请求态。
- MOVE 三个变体在译码稳定后合并为单状态，由 `dir/imm` 组合逻辑选通路。
- 预留端子：`acc_src=03`、`stype=10/11`（旋转环绕 mux，约 16 LUT）。

## 8. 首验清单

1. 复位值：PC=0、CF=0、IR=0。
2. 取指打拍：FETCH 发请求，DECODE 锁存 IR。
3. LOADI：符号扩展正确，非负/负数各测一条。
4. LOAD/STORE：主存往返数据一致，CF 保持。
5. ADD：进位正确写 CF；结果回写 Acc。
6. JC：命中载入目标，不命中保持自增 PC。
7. SHIFT：逻辑左/右、算术右；移出位进 CF；amt 越界掩码。
8. 非法组合进入 ILLEGAL，不误写主存。
9. 首验程序：取常数 → 加法 → 移位 → 条件跳转回绕，跑通后再综合。

## 9. 修订记录

| 版本 | 日期 | 内容 |
|---|---|---|
| v0.1 | 2026-12-13 | 初版：端子使能表、12 状态 FSM、周期账、首验清单 |
| v0.2 | 2026-12-14 | 加法器 B 端反相通路：端子/使能表补 `inv_b`，ADD 译码取 `IR[12]`，ADD2 状态描述接 `~mem_rdata` 选择 |
