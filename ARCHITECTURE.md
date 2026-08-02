# Архитектура и алгоритм распознавания

Документ описывает, как устроено ядро распознавания номеров (ветка `release2.0`).
Все ссылки на функции указывают на исходники `src/ImgLibImpl.pas` и
`tests/runner.pas`.

## 1. Обзор

Распознавание — это **классический детерминированный CV-пайплайн без
машинного обучения**: бинаризация → сегментация → нормализация → сравнение
с шаблонами шрифта → грамматическая проверка. Никакой нейросети, обучения и
внешних данных на этапе распознавания не требуется: только пре-рендеренные
глифы шрифта RoadNumbers и набор эвристик.

Вход — изображение платы (grayscale 8-бит), выход — строка вида
`серия + регион` (8–9 символов). Качество на реальных фото (датасет AUTO.RIA):
exact `43.6%` (test) / `47.1%` (val), точность посимвольно ~75% — подробнее в
`tests/METRICS.md`.

## 2. Структура кода

- **`src/ImgLibTypes.pas`** — типы, настройки стран (`CountrySettings`), константы
  порогов (`cAgreeHits = 0.74`, `cNearMissHits = 0.70`).
- **`src/ImgLibImpl.pas`** — ядро: бинаризация, сегментация, сравнение, грамматика.
- **`src/ImgLibArrayExt.pas`** — операции над массивами изображений
  (профили яркости, локальные максимумы, ресайз).
- **`src/SplineLibBilinear.pas`, `SplineLibLinear.pas`** — сплайн-ресамплинг
  (билейнарный/бикубический/акима).
- **`src/ImgGlyphs.pas`, `src/ImgGlyphsFontData.inc`** — глифы шрифта RoadNumbers
  (пре-рендер из TTF, см. `tools/gen_glyphs.py`).
- **`src/ImgIo.pas`** — загрузка/сохранение изображений (BMP/PNG/PGM).
- **`tests/`** — утилиты: `runner` (CLI/бенчмарк), `selfcheck`, `metrics`,
  `batchtest`, `dumptmpl`, `prep_dataset`.
- **`tools/`** — генераторы: `gen_glyphs.py` (TTF → глифы), `select_sample.py`
  (выборка сэмпла датасета).
- **`scripts/`** — сборка, тесты, бенчмарк, подготовка окружения.

## 3. Пайплайн распознавания

Главный путь — `RecognizeMainSegmentSymbolsNumberFromBWTImageArrayEx`
(`src/ImgLibImpl.pas:2725`):

### Схема

### Диаграмма пайплайна

### Диаграмма пайплайна

```
   IMAGE INPUT (Grayscale 8-bit)
              │
              ▼
┌─────────────────────────────────────┐
│  1️⃣  BINARIZATION                   │
│  ┌───────────────────────────────┐  │
│  │ FindTImageArrayBlackThreshold │  │
│  │  • Otsu method (classic 1979) │  │
│  │  • BlackMass method           │  │
│  │  • FindMin + histogram smooth │  │
│  │  • Range clamp [Min, Max]     │  │
│  │ Result: BW binary image       │  │
│  └───────────────────────────────┘  │
└─────────────────────────────────────┘
              │
              ▼
┌─────────────────────────────────────┐
│  2️⃣  PREPROCESSING                  │
│  ┌───────────────────────────────┐  │
│  │ • CropToPlate                 │  │
│  │   Detect bright plate bounds  │  │
│  │                               │  │
│  │ • RemoveBorderComponents      │  │
│  │   Remove frame touching edges │  │
│  │   Erosion to separate region  │  │
│  │                               │  │
│  │ • StripDenseRows              │  │
│  │   Remove dense horizontal     │  │
│  │   bands (noise)               │  │
│  └───────────────────────────────┘  │
└─────────────────────────────────────┘
              │
              ▼
┌─────────────────────────────────────┐
│  3️⃣  SEGMENTATION (Connected Comp)  │
│  ┌───────────────────────────────┐  │
│  │ CreateLabelsTImageArray       │  │
│  │  • 8-connectivity (flood-fill)│  │
│  │  • Filter by component mass   │  │
│  │    [MinLabelsMass, Max]       │  │
│  │  • Remove edge-touching       │  │
│  │  • Remove too-wide components │  │
│  │ Result: label matrix per char │  │
│  └───────────────────────────────┘  │
└─────────────────────────────────────┘
              │
              ▼
┌─────────────────────────────────────┐
│  4️⃣  NORMALIZATION (Resize)         │
│  ┌───────────────────────────────┐  │
│  │ Per-symbol processing:        │  │
│  │  • Extract bounding box       │  │
│  │  • Square it (pad to NxN)     │  │
│  │  • Spline resize to 16/32/64  │  │
│  │    (Bilinear / Akima)         │  │
│  │  • Re-binarize (threshold)    │  │
│  │ Result: normalized symbol     │  │
│  └───────────────────────────────┘  │
└─────────────────────────────────────┘
              │
              ▼
┌─────────────────────────────────────┐
│  5️⃣  RECOGNITION (Template Match)   │
│  ┌───────────────────────────────┐  │
│  │ FindAndCompareWithTSymbols    │  │
│  │ Array                         │  │
│  │  • 22 templates:              │  │
│  │    1234567890ABCEHKMOPTXY     │  │
│  │  • Pixel-by-pixel comparison  │  │
│  │    hit_ratio = matched_px /   │  │
│  │              total_px         │  │
│  │  • DECISION THRESHOLDS:       │  │
│  │    ✓ hit >= 0.74 (ACCEPT)    │  │
│  │    ◐ 0.70-0.74 (NEAR-MISS)   │  │
│  │    ✗ hit < 0.70 (REJECT)     │  │
│  │  • Symbol = argmax(hits)      │  │
│  └───────────────────────────────┘  │
└─────────────────────────────────────┘
              │
              ▼
┌─────────────────────────────────────┐
│  6️⃣  GRAMMAR FILTER                 │
│  ┌───────────────────────────────┐  │
│  │ RUS License Plate Format:     │  │
│  │ [Pos]  [Type]                 │  │
│  │  0,4,5 → LETTERS only         │  │
│  │  1,2,3 → DIGITS only          │  │
│  │  6+    → REGION (digits+code) │  │
│  │                               │  │
│  │ Logic:                        │  │
│  │  • Length check 8-9 chars     │  │
│  │  • Re-classify by subset      │  │
│  │  • Near-miss recovery         │  │
│  │    (if result too short)      │  │
│  │  • Geometric filter:          │  │
│  │    Height ≥ 0.5 char height  │  │
│  │    Width/Height ≤ 1.6 ratio  │  │
│  └───────────────────────────────┘  │
└─────────────────────────────────────┘
              │
              ▼
┌─────────────────────────────────────┐
│  7️⃣  POST-PROCESSING (runner.pas)   │
│  ┌───────────────────────────────┐  │
│  │ • Retry with PlateCrop        │  │
│  │   if result < min_length      │  │
│  │                               │  │
│  │ • Recover last region digit   │  │
│  │   if hit below threshold      │  │
│  └───────────────────────────────┘  │
└─────────────────────────────────────┘
              │
              ▼
         🎯 OUTPUT
      [SERIES + REGION]
      Example: АБ123РВ789
```

### Data Flow (Тип данных на каждом этапе)

```
TImageArray (pixel matrix)
       │
       ├─→ FindTImageArrayBlackThreshold() → Byte (threshold value)
       │
       ├─→ MonochromeToBWTImageArray() → TImageArray (binary BW)
       │
       ├─→ RemoveBorderComponents() → TImageArray (cleaned)
       │
       ├─→ CreateLabelsTImageArray() → TImageArray (labeled components)
       │
       ├─→ SegmentNMainSymbolsFromBWTImageArray()
       │   └─→ TImagesArray (N individual symbols)
       │       │
       │       ├─→ [Per symbol]:
       │       │   ├─ SegmentSymbolToSquareArray()
       │       │   ├─ aSplineResize() (via SplineLibBilinear/Linear)
       │       │   └─ MonochromeToBWTImagesArray()
       │
       ├─→ RecognizeSymbolsFromBWTImageArray()
       │   ├─→ [For each symbol]:
       │   │   ├─ FindAndCompareWithTSymbolsArray()
       │   │   │   ├─ CompareTImageArray() × 22 templates
       │   │   │   └─ TSymbol {symbol:'A', hit:0.85}
       │   └─→ TSymbolsArray (recognized sequence)
       │
       ├─→ [If Grammar=True]:
       │   ├─ Format validation (positions, types)
       │   ├─ Near-miss recovery
       │   └─ TSymbolsArray (corrected)
       │
       └─→ [Post-processing]:
           ├─ PlateCrop retry (if short)
           ├─ Last digit recovery
           └─→ FINAL RESULT: "AB123VG789"
```

### Template Matching Mechanism

На этапе **распознавания (step 5)** каждый нормализованный символ сравнивается со всеми 22 шаблонами:

```
        Normalized Symbol (32×32)
               │
               ├─→ CompareTImageArray(symbol, template_1) → 0.42
               ├─→ CompareTImageArray(symbol, template_2) → 0.85  ← MAX
               ├─→ CompareTImageArray(symbol, template_3) → 0.12
               ├─→ ...
               ├─→ CompareTImageArray(symbol, template_22) → 0.68
               │
               ▼
        result_symbol = argmax(hits) = 'A' (hit = 0.85)
               │
               ├─ if hit >= 0.74  → ✓ ACCEPT
               ├─ if 0.70 ≤ hit < 0.74  → ◐ NEAR-MISS (used by grammar)
               └─ if hit < 0.70  → ✗ REJECT
```

**Формула сравнения** (`CompareTImageArray`, `:178`):

```
hit_ratio = ∑ (pixels with |value_diff| < threshold) / total_pixels
```

Порог пикселей (`pThreshold`) обычно = 1 (т.е. практически точное совпадение значений).

### Описание
1. **Бинаризация** — адаптивный порог `FindTImageArrayBlackThreshold` (`:1660`):
   метод Otsu / BlackMass / FindMin (сглаживание гистограммы + локальный
   минимум) с зажатием результата в диапазон `[MinThreshold, MaxThreshold]` из
   `CountrySettings`. Попиксельная пороговая обработка — `MonochromeToBWTImageArray`
   (`:1688`).
2. **Препроцессинг**:
   - `CropToPlate` (`:2518`) — обрезка до светлой платы по проекциям яркости;
   - `RemoveBorderComponents` / `RemoveBorderComponentsSmart` (`:2671` / `:2567`) —
     удаление чёрных компонент, касающихся границ (рамка кадра), с эрозией,
     чтобы «оторвать» рамку от цифр региона;
   - `StripDenseRows` (`:2647`) — удаление плотных горизонтальных полос.
3. **Сегментация** — связные компоненты `CreateLabelsTImageArray` (`:1776`):
   8-связность, итеративный flood-fill со стеком. Компоненты фильтруются по
   «массе» (количество пикселей в пределах `[MinLabelsMass, MaxLabelsMass]`,
   вычисленных из пропорций платы), отбрасываются компоненты, касающиеся краёв,
   и слишком широкие.
4. **Нормализация** — каждый символ приводится к квадратному bounding box и
   сплайн-ресайзом (`aResize` в `ImgLibArrayExt.pas:2070`) — до 16/32/64 px,
   метод билейнарный/бикубический/акима, затем ре-бинаризация.
5. **Распознавание** — сравнение с библиотекой из 22 глифов
   `1234567890ABCEHKMOPTXY` (`FindAndCompareWithTSymbolsArray`, `:3249`):
   доля совпавших пикселей `CompareTImageArray` (`:178`) → символ = argmax.
   Совпадение `hit >= cAgreeHits` (0.74) — символ принят; `hit` из
   `[cNearMissHits, cAgreeHits)` (0.70–0.74) — кандидат «вблизи порога»,
   используется грамматикой.
6. **Грамматика** (в `...Ex`, `Grammar=True`):
   - жёсткий формат РФ: позиции 0,4,5 — буквы, 1,2,3 — цифры, регион (6+) —
     только цифры; для длины 8–9 символы пере-классифицируются по
     подмножествам шаблонов (буквы или цифры);
   - при коротком результате (7–8 символов) — вставка near-miss кандидатов
     с геометрическим фильтром (высота ≥ половины символа, ширина/высота ≤ 1.6,
     позиция в хвосте для восстановления 9-й цифры) и повторной проверкой порога.
7. **Ретраи в runner** (`RecognizeImageToText`, `tests/runner.pas:271`):
   - если результат короче минимума — повтор с `PlateCrop` (обрезка платы),
     чтобы вернуть регион, потерянный при слиянии с рамкой;
   - восстановление последней цифры региона, если её hit ниже порога.

Альтернативный режим — `RecognizeRUSNumberFromBWTImageArray` (`:2471`): плата
делится на серию и регион по разделителю `FindDelimiterLine` (`:2242`, поиск
линии по минимумам профиля яркости), зоны распознаются раздельно.

В библиотеке есть и поиск самой платы на кадре — `FindNumberRectangle`
(`:2969`, сравнение Canny-градиентов), но бенчмарк использует изображения,
уже обрезанные до платы.



## 4. Шаблоны

Глифы генерируются из TTF-шрифта `RoadNumbers2.0.ttf` скриптом
`tools/gen_glyphs.py` (рендер при EM=96, кроп по bounding box чернил) в
`src/ImgGlyphsFontData.inc`. Алфавит `1234567890ABCEHKMOPTXY` — тот же набор,
что допускается на российских номерах. При распознавании шаблоны нормализуются
к целевой матрице символа и бинаризуются (порог шаблона в бенчмарке `--tmplthr 252`).

## 5. Сильные стороны

- **Прозрачность и детерминизм** — каждый шаг объясним, результат воспроизводим
  (selfcheck + metrics с фиксированными порогами).
- **Без данных и ML** — не нужна обучающая выборка и GPU; глифы шрифта совпадают
  с реальным стандартом начертания номеров.
- **Жёсткая грамматика** — формат РФ (буквы на позициях 0,4,5, цифры в регионе)
  работает как сильный априор и исправляет часть ошибок распознавания.
- **Адаптивная бинаризация** — несколько методов (Otsu/BlackMass/FindMin) с
  ограничением диапазона устойчивы к изменению освещения.
- **Быстродействие** — ~13 мс на изображение (test 2845 за ~36 с, val 4893 за
  ~63 с) на обычном CPU.
- **Модульность** — настройки вынесены в `CountrySettings`, методы ресайза и
  бинаризации переключаемы из командной строки runner'а.

## 6. Ограничения и слабые места

- **Точность exact всего 43.6% / 47.1%** на реальных фото. Главный источник —
  **ошибки сегментации**: из 2845 изображений test 1232 результата «короче»
  (не хватает символов, чаще всего региона) из-за слияния цифр региона с рамкой
  или шумом после бинаризации. Частично лечится crop-retry и near-miss вставкой,
  но не полностью.
- **Путаницы букв**: `E↔B`, пониженный recall у `8`, `O`, `E` (см. метрики в
  `tests/METRICS.md`) — следствие близости начертаний и чувствительности
  попиксельного сравнения к толщине/шуму.
- **Много эвристик и магических констант** — пороги массы, ширины, `cAgreeHits`
  и т.п. подобраны под формат РФ и качество изображений; перенос на другой
  формат требует их перенастройки.
- **Чувствительность к качеству кадра** — нет коррекции перспективы и поворота;
  сильный шум, размытие, наклон платы, артефакты бинаризации ломают
  сегментацию.
- **Нет этапа детекции в бенчмарке** — изображения уже обрезаны до платы;
  `FindNumberRectangle` есть, но на реальных кадрах не бенчмаркируется.

## 7. Актуальность для 2009 года

Для 2009 года подход был **state of the art для академической работы**:
бинаризация Оцу (классика с 1979 г.), сегментация по связным компонентам,
шаблонное сравнение с попиксельным порогом и грамматическая постобработка —
именно так строились коммерческие ANPR-системы того времени. На этой основе
написана дипломная работа (оценка «отлично») и опубликованы статьи; результатом
руководителя устраивали.

С точки зрения 2026 года методика устарела: современные решения (детекция +
нейро-OCR, например nomeroff-net на основе YOLO/CNN) заметно устойчивее к
шумным реальным кадрам и дают точность значительно выше. Ценность кода —
**воспроизводимость и наглядность**: это готовый, собираемый и тестируемый
пример классического распознавания, пригодный для обучения и сравнения
подходов.
