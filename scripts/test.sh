#!/usr/bin/env bash
# Прогон регрессионных тестов и (опционально) метрик качества.
#
#   scripts/test.sh              — selfcheck (юнит-тесты + сквозное распознавание)
#   scripts/test.sh report.csv   — selfcheck + tests/metrics по отчёту runner
#
# Отчёт CSV генерируется runner: scripts/benchmark.sh <img_dir> report.csv

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$ROOT/scripts/setup_env.sh"

cd "$ROOT/tests"

if [[ ! -x ./selfcheck || ! -x ./make_samples ]]; then
    "$ROOT/scripts/build.sh"
fi

echo "==> selfcheck (юнит-тесты + сквозное распознавание)"
./selfcheck

if [[ -n "${1:-}" ]]; then
    if [[ ! -x ./metrics ]]; then
        "$ROOT/scripts/build.sh"
    fi
    echo "==> metrics $1"
    ./metrics "$1"
fi

echo "==> все тесты пройдены"
