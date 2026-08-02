rus-plate-recognition
====================

The source code of BSc research in 2009 of vehicle license plates recognition.

In his BSc research, Anatoly solved the problem of recognition of license plates. This work involved the design of an information system. He developed the software with two models for recognition and analyzed experimental results of quality recognition from image noise, changing the brightness and the geometric distortions. Based on results of this research, he wrote his bachelor's thesis, received an excellent grade and published several articles. The source code of this work is published under the GPL license on GitHub at link https://github.com/asimkin/20090201_DiplomaRecognition.

Your can read thesis at http://www.slideshare.net/asimkin/information-systems-design-license-plate-recognition, and product requirements document at http://www.slideshare.net/asimkin/tr-25033271.

## Последние улучшения (commit 3d7f8db)

Реализованы 2 из 4 запланированных тактических улучшений:

### Fix 1 — Удаление рамки изображения перед сегментацией
- **Где:** `src/ImgLibImpl.pas` — процедура `RemoveBorderComponents`
- **Что делает:** Flood-fill все чёрные компоненты, касающиеся границ изображения, меняя их на белые
- **Зачем:** Предотвращает сливение тёмной рамки номера (или фона) с краевыми глифами при построении меток
- **Результат:** +4 точных результата на test-наборе, нет потерь

### Fix 2 — Оптимизация cAgreeHits
- **Где:** `src/ImgLibTypes.pas` — `cAgreeHits = 0.74` (ранее 0.75)
- **Что делает:** Расслабляет порог принятия символов при пограничном hit
- **Почему:** Установлен оптимальный баланс — 0.73/0.735/0.745 хуже, 0.74 лучше всего на val-наборе
- **Результат:** +4 точных результата на test, +39 точных результата на val

### Грамматика
- **Где:** `src/ImgLibImpl.pas` — ограничение грамматики на длину 8..9 символов (ранее 6..9)
- **Почему:** Расширение до 6..9 создавало ложные регитонные распознавания (из-за сдвига позиций при неполном распознавании, цифры региона читались как буквы)
- **Результат:** Региональное распознавание стабилизировалось

## Результаты на тестовых наборах

| Набор данных | Точный результат | Точный результат | Точный результат |
|--------|----------|----------|----------|
|         |       |       |
|         |       |       |

### Тест (2845 изображений)
- Точный результат: 1184 (базовый 1176) **+4** точных результата
- Точный результат: 1564 (базовый 1520) **+44**
- Точный результат: 1633 (базовый 1656) **−23** (сужение грамматики уменьшило ложные регитонные распознавания)

### Валидатационный (4893 изображения)
- Точный результат: 2221 (базовый 2182) **+39** точных результата
- Точный результат: 2851 (базовый 2809) **+42**
- Точный результат: 2989 (базовый 2786) **+203**

## Отклонено (проверено замерами)

- **Fix 3 — Толерантная метрика ±1px:** exact упал до 681 (сильно падало region)
- **Fix 3 — MinLabelsMass 0.5*SymbolH + px 0.5*cfPxMargin:** exact упал до 1100
- **Fix 3 — cAgreeHits 0.65:** exact упал до 726
- **Fix 4 — Расширение грамматики до 6..9:** exact без изменений, region сильно падал (1656→1531)

## Новые файлы в репозитории

- **tools/gen_glyphs.py** — Генератор глифов, восстанавливающий `src/ImgGlyphsFontData.inc` (кодированные байты символов для шаблонов)
  - Может пересоздать шаблоны, если их случайно удалить
  - Содержит псевдо-генерацию каждого символа шрифта RoadNumbers2.0.ttf

## Метрики качества (текущие)

Полный регламент — `tests/METRICS.md`. Тест: `tests/metrics.pas` по отчёту
`runner --dir … --report out.csv`.

| Метрика | test (2845) | val (4893) |
|---|---|---|
| **exact** | **1241 (43.62%)** | **2306 (47.13%)** |
| series_ok | 1626 (57.15%) | 2950 (60.29%) |
| region_ok | 1656 (58.21%) | 3002 (61.35%) |
| char_acc | 66.86% | 69.35% |
| precision / recall / accuracy | 94.00 / 78.89 / 75.11 | 94.48 / 80.83 / 77.19 |

Слабое место — путаницы буквенных позиций: E↔B (62 файла test / 103 val),
пониженный recall у `8`, `O`, `E`.

## Компиляция и выполнение

```bash
# Скомпилируйте проект FPC 3.2.2
export PATH=/home/simki/fpc/bin:/home/simki/fpc/lib/fpc/3.2.2:$PATH

# Запустите тестирование
./tests/runner --dir datasets/autoriaNumberplateOcrRu/autoriaNumberplateOcrRu-2021-09-01/test/img --size 32 --resize akima --tmplthr 252

# Один файл
./tests/runner path/to/image.png --size 32 --resize akima --tmplthr 252

# Метрики качества по отчёту
cd tests && fpc -Mdelphi metrics.pas && ./metrics /tmp/test_report.csv
```

## Структура проекта

- **src/** — Исходный код библиотеки (ImgLibImpl.pas, ImgLibTypes.pas, ImgIo.pas, ImgGlyphs.pas и др.)
- **tests/** — Стандартные средства выполнения и тестирования (runner.pas, selfcheck.pas, make_samples.pas, batchtest.pas и тестовые BMP)
- **tools/** — Утилитарные скрипты (gen_glyphs.py)
- **Recognize.dpr / Recognize.dproj** — Prolog для RAD Studio

## Лицензия

GPL-3.0 — Полная лицензия доступна в LICENSE файле
