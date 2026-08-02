#!/usr/bin/env bash
# Сборка всех исполнительных программ из tests/ в каталог tests/.
#
# Программы:
#   runner        распознавание одного файла или набора --dir (отчёт CSV)
#   selfcheck     регрессионные юнит-тесты + сквозное распознавание
#   batchtest     пакетный прогон по каталогу (консольный вывод)
#   make_samples  генератор синтетических пластин (tests/data)
#   dumptmpl      дамп шаблонов символов
#   metrics       метрики качества по отчёту runner (CSV)
#   prep_dataset  создание .expected-файлов по аннотациям датасета (JSON)

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$ROOT/scripts/setup_env.sh"

cd "$ROOT/tests"

# Пакет hash (crc, gzio) нужен runner через ImgLib*; подключаем, если установлен.
EXTRA_FU=()
if [[ -d "$FPC_UNITS/hash" ]]; then
    EXTRA_FU+=("-Fu$FPC_UNITS/hash")
fi

build() {
    local prog="$1"
    shift
    echo "==> fpc $prog.pas"
    fpc -Mdelphi "${EXTRA_FU[@]}" "$@" "$prog.pas" -o"$prog"
}

build runner    -Fu../src
build selfcheck -Fu../src
build batchtest -Fu../src
build make_samples -Fu../src
build dumptmpl  -Fu../src
build metrics
build prep_dataset -Mobjfpc

echo "==> сборка завершена"
