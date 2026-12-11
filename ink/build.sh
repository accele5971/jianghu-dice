#!/bin/sh
# 把 ink/main.ink（含所有 INCLUDE）編譯成 ink/build/main.json。
set -e
cd "$(dirname "$0")"
mkdir -p build
inklecate -o build/main.json main.ink
