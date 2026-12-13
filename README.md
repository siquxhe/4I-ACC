# 4I-ACC

16 位单累加器极简内核，4 条可见指令（MOVE / ADD / JC / SHIFT），传输触发（TTA）风格。

- 目标板：Gowin GW1NZ-1（Sipeed Tang Nano 1K）
- 存储：统一冯·诺依曼 B-SRAM 主存 + MMIO 页
- 状态：设计阶段，RTL 尚未落地

## 仓库布局

- `docs/isa-spec.md` — 指令集编码、语义、地址映射、标志位与约定
- `docs/datapath-fsm.md` — 端子使能表、FSM 状态划分、周期账与首验清单

## 资源预算（GW1NZ-1）

- 1152 LUT4 / 864 FF / 4×18Kbit B-SRAM / 4Kbit 分布式 SSRAM / 无嵌入乘法器
- 主存使用单块 B-SRAM，256×16 起步，深度参数化至 512×16

## 设计定位

教学 / 工具链验证核 / 慢速控制器定位；不追求算力。完备性推导与软件原语见 ISA 文档第 9 节。
