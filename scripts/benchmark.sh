#!/usr/bin/env bash
# Повторяемый бенчмарк на наборе изображений с .expected-файлами.
#
#   scripts/benchmark.sh <img_dir> [report.csv]
#
# Ищет изображения (png/jpg/bmp) рекурсивно в <img_dir>. Для каждого файла
# должен существовать файл <image>.expected с ожидаемым номером.
# Формат отчёта CSV: file,expected,got,exact,series,region.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$ROOT/scripts/setup_env.sh"

IMG_DIR="${1:?usage: scripts/benchmark.sh <img_dir> [report.csv]}"
REPORT="${2:-/tmp/plates_report.csv}"

if [[ ! -x "$ROOT/tests/runner" || ! -x "$ROOT/tests/metrics" ]]; then
    "$ROOT/scripts/build.sh"
fi

cd "$ROOT/tests"

echo "==> runner --dir $IMG_DIR --size 32 --resize akima --tmplthr 252"
./runner --dir "$IMG_DIR" --size 32 --resize akima --tmplthr 252 --report "$REPORT"

echo "==> metrics $REPORT"
./metrics "$REPORT"
