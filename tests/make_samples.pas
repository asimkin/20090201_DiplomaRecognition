program make_samples;
{ Генератор синтетических изображений номеров для тестов.
  Рендерит строку символов глифами ImgGlyphs на белую "пластину"
  и сохраняет BMP + PGM + ожидаемый результат в tests/data/.

  Дополнительные кейсы (режимы):
    noise   - случайные инвертированные пиксели (соль/перец)
    large   - глифы крупного масштаба (большая ячейка)

  Ограничение оригинала: алгоритм не содержит коррекции наклона —
  даже слабый горизонтальный скос (сдвиг строк на 1px) ломает
  сегментацию по вертикальному профилю. Кейс со скосом намеренно
  не включён в регрессионные тесты. }

uses
  Classes, SysUtils,
  ImgLibTypes,
  ImgGlyphs,
  ImgIo;

const
  cCellPx = 6;      // размер ячейки глифа на пластине
  cPlateH = 56;     // высота пластины
  cMargin = 10;     // горизонтальный отступ
  cGap    = 2;      // промежуток между глифами

type
  TMode = (mPlain, mNoise, mLarge);

  TPlateCase = record
    Plate: String;
    Expected: String;
    Mode: TMode;
    CellPx: Integer;
    PlateH: Integer;
  end;

const
  cCases: array[0..4] of TPlateCase = (
    (Plate: 'A123BE'; Expected: 'A123BE'; Mode: mPlain; CellPx: 6;  PlateH: 56),
    (Plate: 'H777ME'; Expected: 'H777ME'; Mode: mPlain; CellPx: 6;  PlateH: 56),
    (Plate: 'K020CX'; Expected: 'K020CX'; Mode: mPlain; CellPx: 6;  PlateH: 56),
    (Plate: 'A123BE'; Expected: 'A123BE'; Mode: mNoise; CellPx: 6;  PlateH: 56),
    (Plate: 'H777ME'; Expected: 'H777ME'; Mode: mLarge; CellPx: 10; PlateH: 100)
  );

// Глифы рендерятся шрифтом RoadNumbers (cFontGlyphs из ImgGlyphsFontData.inc) —
// тем же источником, что и шаблоны распознавания (CreateTSymbolsArrayFromStr).
// Ранее пластины рисовались устаревшими 7x5-битовыми глифами cGlyphDefs,
// что не совпадало с шаблонами и ломало сквозное распознавание.
function GlyphArray(Symbol: Char): TImageArray;
begin
  Result := GlyphSymbolToArray(Symbol, 72, 'RoadNumbers', []);
end;

function GlyphWidth(Symbol: Char; CellPx: Integer): Integer;
var G: TImageArray;
begin
  G := GlyphArray(Symbol);
  Result := Round(Length(G[0]) * (cGlyphRows*CellPx) / Length(G));
end;

procedure DrawGlyph(var Canvas: TImageArray; X, Y: Integer; CellPx: Integer; Symbol: Char);
var G: TImageArray;
    TargetH, TargetW, i, j: Integer;
begin
  G := GlyphArray(Symbol);
  TargetH := cGlyphRows*CellPx;
  TargetW := GlyphWidth(Symbol, CellPx);
  for i := 0 to TargetH - 1 do
    for j := 0 to TargetW - 1 do
      if G[(i * Length(G)) div TargetH, (j * Length(G[0])) div TargetW] < 128 then
        Canvas[Y + i, X + j] := 0;
end;

function BuildPlate(const Plate: String; CellPx, PlateH: Integer): TImageArray;
var H, W, TotalW, i, X, GlyphY: Integer;
begin
  H := PlateH;
  TotalW := 2*cMargin;
  for i := 1 to Length(Plate) do begin
    TotalW := TotalW + GlyphWidth(Plate[i], CellPx);
    if i < Length(Plate) then TotalW := TotalW + cGap;
  end;
  W := TotalW;
  SetLength(Result, H);
  for i := 0 to H - 1 do
    SetLength(Result[i], W);
  for i := 0 to H - 1 do
    FillChar(Result[i][0], W, 255);
  X := cMargin;
  GlyphY := (H - cGlyphRows*CellPx) div 2;
  for i := 1 to Length(Plate) do begin
    DrawGlyph(Result, X, GlyphY, CellPx, Plate[i]);
    X := X + GlyphWidth(Plate[i], CellPx) + cGap;
  end;
end;

// инверсия ~Pct процентов пикселей (воспроизводимо: RandSeed задаётся извне)
procedure AddNoise(var Arr: TImageArray; Pct: Integer);
var i, j: Integer;
begin
  for i := 0 to High(Arr) do
    for j := 0 to High(Arr[i]) do
      if Random(1000) < Pct*10 then
        Arr[i, j] := 255 - Arr[i, j];
end;

// горизонтальный скос: строка y сдвигается на Round(Shift*(y - H/2))
// УДАЛЁН: оригинал не содержит коррекции наклона, кейс не используется.

var
  i: Integer;
  Arr: TImageArray;
  Path, CaseName: String;
begin
  if ParamCount > 0 then Path := IncludeTrailingPathDelimiter(ParamStr(1))
  else Path := IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0)) + 'data');
  if not DirectoryExists(Path) then
    if not CreateDir(Path) then begin
      WriteLn('make_samples: cannot create dir ' + Path);
      Halt(1);
    end;
  for i := 0 to High(cCases) do begin
    CaseName := 'plate' + IntToStr(i);
    Arr := BuildPlate(cCases[i].Plate, cCases[i].CellPx, cCases[i].PlateH);
    case cCases[i].Mode of
      mNoise: begin
        RandSeed := 12345;
        AddNoise(Arr, 1); // ~1% пикселей
      end;
    end;
    ArrayToBmp(Arr, Path + CaseName + '.bmp');
    ArrayToPgm(Arr, Path + CaseName + '.pgm');
    with TStringList.Create do begin
      Add(cCases[i].Expected);
      SaveToFile(Path + CaseName + '.expected');
      Free;
    end;
    WriteLn('wrote ' + CaseName + '.bmp/.pgm (expected "' + cCases[i].Expected + '")');
  end;
end.
