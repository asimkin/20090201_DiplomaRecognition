#!/usr/bin/env bash
# Скачивание и подготовка датасета AUTO.RIA Numberplate OCR RU (лицензия CC BY 4.0).
#
#   scripts/fetch_dataset.sh [out_dir]
#
# 1) скачивает официальный архив (~1.5 ГБ) с nomeroff.net.ua/datasets
#    в out_dir (по умолчанию ~/datasets);
# 2) распаковывает его;
# 3) запускает tests/prep_dataset --write — генерирует .expected-файлы
#    из аннотаций <split>/ann/*.json;
# 4) печатает сводку (test/val/train, license.txt).
#
# Источник данных: проект ria-com/nomeroff-net
# (https://github.com/ria-com/nomeroff-net), данные предоставлены
# сообществом Habr.com, лицензия Creative Commons BY 4.0.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$ROOT/scripts/setup_env.sh"

OUT_DIR="${1:-$HOME/datasets}"
URL="https://nomeroff.net.ua/datasets/autoriaNumberplateOcrRu-2021-09-01.zip"
ZIP_NAME="autoriaNumberplateOcrRu-2021-09-01.zip"
DATA_DIR="$OUT_DIR/autoriaNumberplateOcrRu-2021-09-01"

mkdir -p "$OUT_DIR"

if command -v curl >/dev/null 2>&1; then
    download() { curl -fL --progress-bar -o "$OUT_DIR/$ZIP_NAME" "$URL"; }
elif command -v wget >/dev/null 2>&1; then
    download() { wget -c -q --show-progress -O "$OUT_DIR/$ZIP_NAME" "$URL"; }
else
    echo "error: нужен curl или wget для скачивания датасета" >&2
    exit 1
fi

if [[ -d "$DATA_DIR" ]]; then
    echo "==> датасет уже распакован: $DATA_DIR (пропускаю скачивание)"
elif [[ -f "$OUT_DIR/$ZIP_NAME" ]]; then
    echo "==> архив уже скачан: $OUT_DIR/$ZIP_NAME"
    echo "==> распаковка..."
    unzip -q "$OUT_DIR/$ZIP_NAME" -d "$OUT_DIR"
else
    echo "==> скачивание датасета (~1.5 ГБ): $URL"
    download
    echo "==> распаковка..."
    unzip -q "$OUT_DIR/$ZIP_NAME" -d "$OUT_DIR"
fi

if [[ ! -f "$DATA_DIR/license.txt" ]]; then
    echo "error: не найден license.txt в $DATA_DIR — структура архива неожиданная" >&2
    exit 1
fi

if [[ ! -x "$ROOT/tests/prep_dataset" ]]; then
    "$ROOT/scripts/build.sh"
fi

echo "==> генерация .expected-файлов из аннотаций ann/ (prep_dataset --write)"
"$ROOT/tests/prep_dataset" "$DATA_DIR" --write

echo "==> сводка датасета:"
for split in test val train; do
    if [[ -d "$DATA_DIR/$split/img" ]]; then
        n_png=$(find "$DATA_DIR/$split/img" -maxdepth 1 -name '*.png' | wc -l)
        n_exp=$(find "$DATA_DIR/$split/img" -maxdepth 1 -name '*.expected' | wc -l)
        echo "    $split: $n_png изображений, $n_exp .expected"
    fi
done
echo "    лицензия: $DATA_DIR/license.txt"
echo "==> готово. Бенчмарк: scripts/benchmark.sh $DATA_DIR/test/img"
