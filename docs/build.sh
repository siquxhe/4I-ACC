#!/usr/bin/env bash
# 4I-ACC Gowin 开源链路构建脚本（OSS CAD Suite）
# 用法： ./docs/build.sh [顶层模块名]，默认 top
# 约定： 顶层 Verilog 与 CST 放在当前工作目录，命名 <TOP>.v / <TOP>.cst
set -euo pipefail

OSS_ROOT="${OSS_ROOT:-/home/user/oss-cad-suite/oss-cad-suite}"
source "$OSS_ROOT/environment"

TOP=${1:-top}
DEVICE=GW1NZ-LV1QN48C6/I5   # nextpnr 完整料号
PACKDEV=GW1NZ-1             # gowin_pack 器件短名

echo "==> [1/3] yosys synth_gowin"
yosys -p "read_verilog ${TOP}.v; synth_gowin -top ${TOP} -json ${TOP}.json"

echo "==> [2/3] nextpnr-himbaechel P&R"
nextpnr-himbaechel \
    --device "${DEVICE}" \
    --json "${TOP}.json" \
    --write "${TOP}_pnr.json" \
    --top "${TOP}" \
    --vopt cst="${TOP}.cst"

echo "==> [3/3] gowin_pack"
gowin_pack -d "${PACKDEV}" -o "${TOP}.fs" "${TOP}_pnr.json"

echo "bitstream: ${TOP}.fs"
