#!/usr/bin/env bash
# 4I-ACC Gowin 开源链路构建脚本（OSS CAD Suite）
# 用法： ./docs/build.sh [顶层模块名]，默认 cpu_top
# 约定： RTL 全部位于 rtl/，CST 位于 constraints/<TOP>.cst，产物落在 build/
set -euo pipefail

OSS_ROOT="${OSS_ROOT:-/home/user/oss-cad-suite/oss-cad-suite}"
source "$OSS_ROOT/environment"

TOP=${1:-cpu_top}
DEVICE=GW1NZ-LV1QN48C6/I5   # nextpnr 完整料号
PACKDEV=GW1NZ-1             # gowin_pack 器件短名

mkdir -p build
SRC=$(ls rtl/*.v | tr '\n' ' ')

echo "==> [1/3] yosys synth_gowin"
yosys -p "read_verilog ${SRC}; synth_gowin -top ${TOP} -json build/${TOP}.json"

echo "==> [2/3] nextpnr-himbaechel P&R"
nextpnr-himbaechel \
    --device "${DEVICE}" \
    --json "build/${TOP}.json" \
    --write "build/${TOP}_pnr.json" \
    --top "${TOP}" \
    --vopt cst="constraints/${TOP}.cst"

echo "==> [3/3] gowin_pack"
gowin_pack -d "${PACKDEV}" -o "build/${TOP}.fs" "build/${TOP}_pnr.json"

echo "bitstream: build/${TOP}.fs"
