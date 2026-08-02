#!/usr/bin/env bash
# Настройка окружения сборки: Free Pascal 3.2.2 и Python (numpy/Pillow).
#
# При запуске как `source scripts/setup_env.sh` экспортирует переменные
# FPC_UNITS и PATH в текущую оболочку. При запуске как скрипт печатает
# сводку по окружению.
#
# Требуется:
#   - fpc в PATH (Free Pascal 3.2.2). Установка:
#       Debian/Ubuntu:  sudo apt install fpc
#       Официальный пакет: https://www.freepascal.org/download.var
#   - python3 (необязательно; нужен только для tools/gen_glyphs.py):
#       python3 -m pip install -r requirements.txt

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

die() { echo "error: $*" >&2; exit 1; }
warn() { echo "warning: $*" >&2; }

# --- Free Pascal ---
if ! command -v fpc >/dev/null 2>&1; then
    die "Free Pascal (fpc) не найден в PATH.
Установите FPC 3.2.2 (Debian/Ubuntu: sudo apt install fpc)
или добавьте каталог bin локальной сборки FPC в PATH."
fi

FPC_BIN_DIR="$(cd "$(dirname "$(command -v fpc)")" && pwd)"
FPC_PREFIX="$(dirname "$FPC_BIN_DIR")"
FPC_ARCH="$(uname -m)"
FPC_OS="$(uname -s | tr '[:upper:]' '[:lower:]')"
case "$FPC_OS" in
    linux) FPC_OS_TARGET="linux" ;;
    darwin) FPC_OS_TARGET="darwin" ;;
    *) die "неподдерживаемая ОС: $FPC_OS" ;;
esac

# Каталог с компилятором ppc* (обычно <prefix>/lib/fpc/<version>).
# Добавляем его в PATH: драйвер fpc запускает ppcx64 по имени и на части
# сборок не находит его без этого каталога в PATH.
PPC_DIR=""
for d in "$FPC_PREFIX"/lib/fpc/*/; do
    [[ -d "$d" ]] || continue
    for c in "$d"ppc*; do
        if [[ -x "$c" ]]; then
            PPC_DIR="${d%/}"
            break 2
        fi
    done
done
if [[ -n "$PPC_DIR" ]]; then
    export PATH="$PPC_DIR:$PATH"
fi

FPC_VERSION="$(fpc -iV)"
if [[ "$FPC_VERSION" != 3.2.2* ]]; then
    warn "используется FPC $FPC_VERSION, целевая версия — 3.2.2"
fi

FPC_UNITS="$FPC_PREFIX/lib/fpc/$FPC_VERSION/units/$FPC_ARCH-$FPC_OS_TARGET"
if [[ ! -d "$FPC_UNITS" ]]; then
    die "каталог юнитов FPC не найден: $FPC_UNITS"
fi

export FPC_UNITS
export PATH="$FPC_BIN_DIR:$FPC_UNITS:$PATH"

# --- Python (для tools/gen_glyphs.py) ---
PYTHON="${PYTHON:-python3}"
if command -v "$PYTHON" >/dev/null 2>&1; then
    if ! "$PYTHON" -c 'import numpy, PIL' >/dev/null 2>&1; then
        warn "numpy/Pillow не установлены для $PYTHON.
Генерация шрифта (scripts/gen_font.sh) недоступна.
Установите зависимости:  $PYTHON -m pip install -r \"$ROOT/requirements.txt\""
    fi
else
    warn "python3 не найден — генерация шрифта (scripts/gen_font.sh) недоступна"
fi

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "FPC:       $FPC_BIN_DIR/fpc ($FPC_VERSION)"
    echo "FPC_UNITS: $FPC_UNITS"
    if command -v "$PYTHON" >/dev/null 2>&1; then
        echo "Python:    $PYTHON"
    else
        echo "Python:    не найден"
    fi
fi
