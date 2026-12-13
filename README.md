# 4I-ACC

16 位单累加器极简内核，4 条可见指令（MOVE / ADD / JC / SHIFT），传输触发（TTA）风格。

- 目标板：Gowin GW1NZ-1（Sipeed Tang Nano 1K）
- 存储：统一冯·诺依曼 B-SRAM 主存 + MMIO 页
- 状态：v1 RTL 落地，boot 程序 + 常驻常数固化进 B-SRAM 初始化载荷，单元/系统/乘法自检仿真 PASS，开源链路综合出位流（LUT4 79%，@12 MHz PASS）

## 仓库布局

- `docs/isa-spec.md` — 指令集编码、语义、地址映射、标志位与约定
- `docs/datapath-fsm.md` — 端子使能表、FSM 状态划分、周期账与首验清单
- `docs/flags-spec.md` — CF/N/Z/V 标志定义、写入规则与端口变更
- `docs/boot-image.md` — 主存初始化载荷：boot 代码、常驻常数与落地机制
- `docs/mul-routine.md` — 路线 C 有符号软件乘法例程（槽位、算法、自检用例）
- `docs/rtl-tickets.md` — T1–T14 端口契约、依赖与验收批次
- `docs/toolchain.md` — OSS CAD Suite 版本基线、器件参数与 CST 踩坑
- `docs/build.sh` — 三阶段构建脚本（yosys → nextpnr → gowin_pack）
- `docs/synth-report.md` — 仿真/综合回归资源、频率与遗留项
- `rtl/` — 全部可综合 Verilog 模块
- `tb/` — 单元自检与系统首验 testbench
- `constraints/` — 顶层 CST 引脚约束

## 资源预算（GW1NZ-1）

- 1152 LUT4 / 864 FF / 4×18Kbit B-SRAM / 4Kbit 分布式 SSRAM / 无嵌入乘法器
- 主存使用单块 B-SRAM，256×16 起步，深度参数化至 512×16

## 设计定位

教学 / 工具链验证核 / 慢速控制器定位；不追求算力。完备性推导与软件原语见 ISA 文档第 9 节。
