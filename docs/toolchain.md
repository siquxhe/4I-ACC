# 4I-ACC 工具链流程（OSS CAD Suite）

## 1. 概述

目标器件：Gowin GW1NZ-1（Sipeed Tang Nano 1K）。综合、布局布线、打包、烧录全部走开源链路：yosys + nextpnr-himbaechel + apycula(gowin_pack) + openFPGALoader。

配套文档：`isa-spec.md`（指令集）、`datapath-fsm.md`（数据通路与 FSM）。

## 2. 环境与安装

| 项 | 内容 |
|---|---|
| 套件来源 | oss-cad-suite-build nightly `2026-12-12`，包名 `oss-cad-suite-linux-x64-20261212.tgz` |
| 套件根目录 | `/home/user/oss-cad-suite/oss-cad-suite`（含 `bin/` `py3bin/` `lib/` `environment`） |
| 激活脚本 | `/home/user/oss-cad-suite/activate.sh`，用法 `source` 引入；内部 source 套件 `environment` |
| 已装 Python 依赖 | numpy 2.4.6、msgspec 0.23.0、fastcrc（gowin_pack 性能依赖） |

激活后自动注入：`PATH` 加 `bin:py3bin`，`VERILATOR_ROOT`、`GHDL_PREFIX` 指向套件内目录。

### 工具版本

| 工具 | 版本 | 用途 |
|---|---|---|
| yosys | 0.71+243 (f67048a5f) | 综合 `synth_gowin` |
| nextpnr-himbaechel | 0.11.1-163-g37888f6a | Gowin 布局布线 |
| gowin_pack (apycula) | 0.37.dev24+g924a00aff | 打包可烧录 `.fs` |
| openFPGALoader | 1.2.0 | JTAG 探测、SRAM 下载、外置 Flash 烧写 |
| iverilog / vvp | 14.0 devel | 行为仿真，出 `.vcd` |
| sby | 0.71-7 | 形式验证（BMC/Prove/Cover） |
| slang | 12.1.0 | SV/Verilog 解析与 lint 前端 |
| verilator | 5.055 devel | 可综合性 lint |

## 3. 器件参数约定

nextpnr 与 gowin_pack 的器件参数别混用：

| 用途 | 取值 |
|---|---|
| nextpnr `--device` | `GW1NZ-LV1QN48C6/I5`（完整料号） |
| gowin_pack `-d` | `GW1NZ-1`（器件短名） |
| family vopt | 1K 不加 `--vopt family=...` |

## 4. 构建流程

一键脚本：`docs/build.sh`，用法 `./docs/build.sh [顶层模块名]`（默认 `top`）。约定顶层 Verilog 与 CST 放在当前工作目录，命名 `<TOP>.v` / `<TOP>.cst`。

三阶段命令：

```bash
# 1. 综合
yosys -p "read_verilog ${TOP}.v; synth_gowin -top ${TOP} -json ${TOP}.json"

# 2. 布局布线（CST 走 --vopt cst，不是 --cst）
nextpnr-himbaechel \
    --device GW1NZ-LV1QN48C6/I5 \
    --json ${TOP}.json \
    --write ${TOP}_pnr.json \
    --top ${TOP} \
    --vopt cst=${TOP}.cst

# 3. 打包
gowin_pack -d GW1NZ-1 -o ${TOP}.fs ${TOP}_pnr.json
```

产物：`${TOP}.json`（综合网表）、`${TOP}_pnr.json`（布线网表）、`${TOP}.fs`（位流）。

## 5. 约束文件（CST）格式与坑

```
IO_LOC "clk" 47;
IO_LOC "rst_n" 13;
IO_LOC "led_r" 9;
```

- 注释只用 `//`；不支持 `#` 行尾注释，也不支持 `port=pin` 写法（否则全部约束 Invalid、报 Unconstrained IO）。
- Tang Nano 1K 关键引脚：clk=47，rst_n=13，LED_R=9 / LED_G=11 / LED_B=10；LED 与按键均低有效。
- nextpnr 不认独立 `--cst` 参数，约束必须经 `--vopt cst=<file.cst>` 传入 himbaechel uarch。

## 6. 已知限制

- 片上无 DSP 块、无嵌入乘法器：RTL 中不出现 `*` `/`；乘除走软件移位累加 / 试减循环。
- openFPGALoader 不能写 GW1NZ-1 内部 embFlash；需要掉电固化时走高云官方工具链。
- 烧录需在接板的桌面侧进行；云端 VM 无 JTAG 探针，不做 `--detect`。
- 套件不带 sv2v / surelog，没有独立 SV→Verilog 转换链；SV 综合前端走 yosys `read_slang`。

## 7. 冒烟验证记录

首验设计：24 位计数器驱动 `led_r`（27MHz 晶振输入）。

| 项 | 结果 |
|---|---|
| DFFC | 24 |
| LUT4 / LUT1 | 5 / 3 |
| IBUF / OBUF | 2 / 1 |
| ALU | 26 |
| 最高频率 | 183.22 MHz，PASS @12 MHz |
| 位流产物 | `top.fs`，344K |

### 构建核对清单

1. yosys：0 error 0 warning，CHECK pass，无未清理进程。
2. nextpnr：无 `Unconstrained IO`，`Program finished normally`。
3. gowin_pack：`.fs` 生成且大小非 0。
4. 频率报告：目标频率 PASS。

## 8. 修订记录

| 版本 | 日期 | 内容 |
|---|---|---|
| v0.1 | 2026-12-13 | 初版：工具版本、器件参数、三阶段流程、CST 坑、冒烟记录 |
