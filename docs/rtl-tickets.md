# 4I-ACC RTL 工单拆解（v0.1）

依据 `datapath-fsm.md` 的端子模型、使能表与 12 状态 FSM 拆分。拆分原则：组合模块先行 → 寄存器端子 → 存储封装 → 译码 → 控制 FSM → 顶层集成 → 系统验证。每张工单带端口契约、功能规格、验收标准和依赖；端口表即跨模块冻结契约。

## 1. 目录与编码约定

```
rtl/            各模块 Verilog
tb/             单元 testbench 与系统 tb
constraints/    CST 约束
build/          综合产物（gitignore）
```

- 时钟 `clk` 上升沿，`rst_n` 低有效异步复位；使能信号高有效。
- 16 位数据通路，12 位 PC/地址；RTL 不出现 `*` `/`，不推断 DSP。
- v1 用 Verilog-2005 可综合子集；lint 走 slang + verilator，仿真走 iverilog/vvp。
- 复位值：PC=0、IR=0、CF=0；Acc 不定义，由首条指令写入。

## 2. 工单清单

### T1 `adder16.v` — 16 位加法器

- **依赖**：无
- **端口**：`a[15:0]` `b[15:0]` `sum[15:0]` `cout`
- **规格**：无符号 16 位加；`cout` 为 bit15 进位输出。v1 行波进位，接口预留后续替换 Kogge-Stone。
- **验收**：0+0、FFFF+1（cout=1, sum=0）、8000+8000、随机 100 组；无 latch；无乘除运算。

### T2 `imm_extender.v` — 立即数符号扩展

- **依赖**：无
- **端口**：`din[11:0]` `dout[15:0]`
- **规格**：符号扩展，`dout[15:12] = din[11]`。
- **验收**：非负 0..7FF、负数 800..FFF 各覆盖；纯组合逻辑。

### T3 `pc_reg.v` — 12 位程序计数器

- **依赖**：无
- **端口**：`clk` `rst_n` `pc_inc` `pc_load` `target[11:0]` `q[11:0]`
- **规格**：复位 0；优先级 `pc_load > pc_inc`，否则保持；0xFFF 自增回绕 0x000。
- **验收**：复位值、自增序列、load 覆盖、保持、回绕各测一组。

### T4 `ir_reg.v` — 指令寄存器

- **依赖**：无
- **端口**：`clk` `rst_n` `ir_load` `d[15:0]` `q[15:0]`
- **规格**：复位 0；`ir_load` 门控写。
- **验收**：load 写新值；load=0 保持；复位清 0。

### T5 `flag_reg.v` — 进位标志

- **依赖**：无
- **端口**：`clk` `rst_n` `cf_we_a` `adder_cout` `cf_we_s` `shift_out` `q`（CF）
- **规格**：复位 0；两路独立写使能，未写保持。
- **验收**：仅对应 we 生效；另一路不影响；复位清 0。

### T6 `acc_reg.v` — 累加器 + 输入 mux

- **依赖**：T1、T2
- **端口**：`clk` `rst_n` `acc_load` `acc_src[1:0]` `d_mem[15:0]` `d_imm[15:0]` `d_adder[15:0]` `d_shifter[15:0]` `q[15:0]`
- **规格**：mux 选择 00=mem、01=imm、10=adder、11=shifter；`acc_load` 门控；`acc_src=03` 预留。
- **验收**：四路源各加载一次；load=0 保持；复位态不定义。

### T7 `barrel_shifter16.v` — 桶形移位器

- **依赖**：无
- **端口**：`din[15:0]` `sdir` `stype[1:0]` `amt[3:0]` `dout[15:0]` `outbit`
- **规格**：左移逻辑填 0；右移 `stype=00` 逻辑填 0、`01` 算术填 `din[15]`；10/11 预留；amt mod 16；`outbit` 为链尾移出位。
- **验收**：左移 / 逻辑右 / 算术右多组用例；amt=0 直通；移出位正确；面积 ≤100 LUT。

### T8 `mem_wrap.v` — 单端口 B-SRAM 封装

- **依赖**：无
- **端口**：`clk` `addr[11:0]` `rdata[15:0]` `wdata[15:0]` `we`；参数 `DEPTH=256`（可配 512）
- **规格**：单端口 B-SRAM；同步读，地址/we 寄存，rdata 下一拍；读写不同周期；预留 MMIO 译码端口；支持 init 载荷（boot 程序/常数）。
- **验收**：写-读回环；读时序确定；综合推断 BSRAM 而非分布式 RAM。

### T9 `decoder.v` — 指令译码

- **依赖**：无
- **端口**：输入 `IR[15:0]`；输出 `op[1:0]` `dir` `imm` `data[11:0]` `addr[13:0]` `target[13:0]` `sdir` `stype[1:0]` `amt[3:0]` `illegal`
- **规格**：字段位段按 `isa-spec.md`；非法条件 `dir=1 且 imm=1`；纯组合。
- **验收**：四条指令编码各一例；非法组合置位；字段切片正确。

### T10 `control_fsm.v` — 控制状态机

- **依赖**：T1–T9 接口冻结
- **端口**：输入 `clk` `rst_n` `op` `dir` `imm` `CF` `illegal`；输出 `pc_inc` `pc_load` `ir_load` `acc_load` `acc_src[1:0]` `cf_we_a` `cf_we_s` `mem_we` `mem_addr_sel`，调试用状态号输出
- **规格**：12 态 RESET/FETCH/DECODE/M_IMM/M_RD1/M_RD2/M_WR/ADD1/ADD2/JC/SHIFT/ILLEGAL；路由按 `datapath-fsm.md` 状态表；ILLEGAL 按 NOP 回 FETCH。
- **验收**：全部指令状态转移覆盖；使能序列与周期账一致；非法态不误写 mem/Acc；复位进 FETCH。

### T11 `4i_acc_top.v` — 顶层集成

- **依赖**：T10
- **端口**：`clk` `rst_n`，MMIO 端口预留
- **规格**：实例化全部模块并接端子；无未连接/多驱动。
- **验收**：yosys 综合通过；nextpnr 无 Unconstrained IO；端口与 CST 一致。

### T12 单元 tb 套件

- **依赖**：随 T1–T9
- **文件**：`tb/*_tb.v`
- **规格**：每个模块自检式 testbench，iverilog 跑通，pass/fail 退出码。
- **验收**：全部单元 0 失败；关键路径出 VCD。

### T13 系统首验 `tb_cpu.v`

- **依赖**：T11
- **规格**：时钟驱动，仿真 RAM 加载首验程序：LOADI 常数 → ADD 内存常数 → SHL/SHR → JC 回绕；验证 CF 写/保持、PC 自增与命中。
- **验收**：对应 `datapath-fsm.md` 首验清单 1–9；Acc/CF/PC 期望值逐项核对；出 VCD。

### T14 约束与构建回归

- **依赖**：T11、T13
- **文件**：`constraints/4i_acc_top.cst`
- **规格**：clk=47、rst_n=13；LED/MMIO 后续接入；跑 `docs/build.sh` 出 `.fs`。
- **验收**：位流非 0；频率 PASS；资源报告归档到 docs。

## 3. 执行批次（DAG）

- **批次 1（并行）**：T1、T2、T3、T4、T5、T7、T8、T9 —— 彼此无依赖，端口契约已冻结。
- **批次 2**：T6（依赖 T1 加法器结果、T2 立即数通路）；T12 单元 tb 随各模块并行补。
- **批次 3**：T10 控制 FSM（等前 9 个模块接口冻结）。
- **批次 4**：T11 顶层集成、T13 系统首验。
- **批次 5**：T14 约束与构建回归。

## 4. 接口冻结与变更控制

- 每张工单的端口表即跨模块契约；端口增删必须先改 `datapath-fsm.md` 修订记录，再动工单。
- 预留位：`acc_src=03`、`stype=10/11`（旋转）不在 v1 实现，行为在工单内注明。
- MMIO 页译码（`addr[8]=1`）不在 T8 内实现，只留端口，待外设工单接入。

## 5. 修订记录

| 版本 | 日期 | 内容 |
|---|---|---|
| v0.1 | 2026-12-13 | 初版：T1–T14 端口契约、依赖、验收标准与执行批次 |
