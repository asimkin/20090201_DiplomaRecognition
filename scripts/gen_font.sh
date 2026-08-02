#!/usr/bin/env bash
# Регенерация src/ImgGlyphsFontData.inc из RoadNumbers2.0.ttf.
#
# Требует python3 с numpy и Pillow (см. scripts/setup_env.sh).
# Результат детерминирован и совпадает с коммит-версией, если
# RoadNumbers2.0.ttf и tools/gen_glyphs.py не менялись.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$ROOT/scripts/setup_env.sh"

PYTHON="${PYTHON:-python3}"
if ! "$PYTHON" -c 'import numpy, PIL' >/dev/null 2>&1; then
    echo "error: нужны numpy и Pillow. Установите: $PYTHON -m pip install -r \"$ROOT/requirements.txt\"" >&2
    exit 1
fi

cd "$ROOT"
"$PYTHON" tools/gen_glyphs.py
echo "==> обновлён src/ImgGlyphsFontData.inc"
