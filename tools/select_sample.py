#!/usr/bin/env python3
"""Детерминированная выборка реальных пластин из датасета в tests/data/.

Копирует <count> случайных изображений *.png и их файлы <имя>.expected
из <dataset_img_dir> в каталог --out (по умолчанию tests/data), сохраняя
исходные имена. Старые файлы в каталоге назначения удаляются.

Пример:
    tools/select_sample.py /path/to/autoria.../test/img --count 100 --seed 42
"""
import argparse
import os
import random
import shutil


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('img_dir', help='каталог с *.png и *.expected (test/img)')
    ap.add_argument('--count', type=int, default=100)
    ap.add_argument('--seed', type=int, default=42)
    ap.add_argument('--out', default=None)
    args = ap.parse_args()

    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out = args.out or os.path.join(root, 'tests', 'data')

    imgs = sorted(f for f in os.listdir(args.img_dir) if f.lower().endswith('.png'))
    if not imgs:
        raise SystemExit('error: в %s нет *.png' % args.img_dir)
    if args.count > len(imgs):
        raise SystemExit('error: запрошено %d, доступно %d' % (args.count, len(imgs)))

    random.seed(args.seed)
    chosen = random.sample(imgs, args.count)

    os.makedirs(out, exist_ok=True)
    removed = 0
    for f in sorted(os.listdir(out)):
        if f.endswith(('.png', '.expected', '.bmp', '.pgm')):
            os.remove(os.path.join(out, f))
            removed += 1

    copied = 0
    for name in chosen:
        base = os.path.splitext(name)[0]
        expected = base + '.expected'
        if not os.path.exists(os.path.join(args.img_dir, expected)):
            raise SystemExit('error: нет %s рядом с %s' % (expected, name))
        shutil.copy2(os.path.join(args.img_dir, name), os.path.join(out, name))
        shutil.copy2(os.path.join(args.img_dir, expected), os.path.join(out, expected))
        copied += 1

    print('seed=%d: выбрано %d из %d -> %s (удалено старых: %d)'
          % (args.seed, copied, len(imgs), out, removed))


if __name__ == '__main__':
    main()
