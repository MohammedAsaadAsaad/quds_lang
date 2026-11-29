#!/usr/bin/env bash
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
case "$(uname -s)" in
  Linux*)  gcc -O2 -shared -fPIC "$DIR/vitals_engine.c" -o "$DIR/libquds_vitals.so" ;;
  Darwin*) clang -O2 -shared -fPIC "$DIR/vitals_engine.c" -o "$DIR/libquds_vitals.dylib" ;;
  *)       gcc -O2 -shared "$DIR/vitals_engine.c" -o "$DIR/quds_vitals.dll" ;;
esac
echo "Built native vitals library in $DIR"
