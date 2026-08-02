program selfcheck;
{ Юнит-тесты портированного ядра. Без фреймворка: каждый тест
  вызывает Check(cond, msg), счётчики, выход с кодом <> 0 при провале. }

uses
  SysUtils, Math,
  ImgLibTypes,
  ImgLibArrayExt,
  ImgLibImpl,
  ImgGlyphs,
  ImgIo;

var
  gPassed, gFailed: Integer;

procedure Check(Cond: Boolean; const Msg: String);
begin
  if Cond then Inc(gPassed)
  else begin
    Inc(gFailed);
    WriteLn('FAIL: ' + Msg);
  end;
end;

procedure CheckEq(Actual, Expected: Integer; const Msg: String);
begin
  if Actual = Expected then Inc(gPassed)
  else begin
    Inc(gFailed);
    WriteLn(Format('FAIL: %s (actual=%d, expected=%d)', [Msg, Actual, Expected]));
  end;
end;

procedure CheckEqS(const Actual, Expected: String; const Msg: String);
begin
  if Actual = Expected then Inc(gPassed)
  else begin
    Inc(gFailed);
    WriteLn('FAIL: ' + Msg + ' (actual="' + Actual + '", expected="' + Expected + '")');
  end;
end;

procedure MakeBWPattern(out Arr: TImageArray; W, H: Integer; const Pattern: String);
var i, j, k: Integer;
begin
  SetLength(Arr, H);
  for i := 0 to H - 1 do begin
    SetLength(Arr[i], W);
    for j := 0 to W - 1 do Arr[i, j] := 255;
  end;
  // Pattern: символ '#' = чёрный пиксель, '.' = белый, строки разделены ';'
  k := 1;
  for i := 0 to H - 1 do begin
    for j := 0 to W - 1 do begin
      while (k <= Length(Pattern)) and (Pattern[k] = ';') do Inc(k);
      if (k <= Length(Pattern)) and (Pattern[k] = '#') then Arr[i, j] := 0;
      Inc(k);
    end;
  end;
end;

procedure TestRoundToByte;
begin
  CheckEq(tRoundToByte(-5), 0, 'tRoundToByte(-5) clamp');
  CheckEq(tRoundToByte(300), 255, 'tRoundToByte(300) clamp');
  CheckEq(tRoundToByte(100.4), 100, 'tRoundToByte(100.4)');
  CheckEq(tRoundToByte(100.6), 101, 'tRoundToByte(100.6)');
end;

procedure TestArrayExt;
var A: TImageArray;
    D: TDWordArray;
begin
  aSetLength(A, 3, 4);
  CheckEq(Length(A), 3, 'aSetLength rows');
  CheckEq(Length(A[2]), 4, 'aSetLength cols');
  A[0, 0] := 7;
  aAddToArray(D, 1);
  aAddToArray(D, 2);
  aAddToArray(D, 3);
  CheckEq(Length(D), 3, 'aAddToArray length');
  CheckEq(D[2], 3, 'aAddToArray value');
  aQuickSort(D);
  Check(D[0] <= D[2], 'aQuickSort ordered');
end;

procedure TestBinarizeThreshold;
var Arr: TImageArray;
    Th: Byte;
    Sett: TBinarizeSetting;
begin
  Sett := CountrySettings[RUS].BinarSetting; // PercentMass=25, Min=70, Max=185
  // 30% чёрных -> порог в нижней части гистограммы (0), clamp -> MinThreshold=70
  MakeBWPattern(Arr, 10, 10, '##########;##########;##########;..........;..........;..........;..........;..........;..........;..........');
  Th := FindTImageArrayBlackThreshold(Arr, Sett);
  CheckEq(Th, 70, 'black threshold (30% black) -> MinThreshold');
  // 3% чёрных -> доля чёрного меньше PercentMass, порог сжимается к
  // MinThreshold (а не растёт к MaxThreshold), clamp -> 70
  MakeBWPattern(Arr, 10, 10, '###.......;..........;..........;..........;..........;..........;..........;..........;..........;..........');
  Th := FindTImageArrayBlackThreshold(Arr, Sett);
  CheckEq(Th, 70, 'black threshold (3% black) -> MinThreshold');
end;

procedure TestLabels;
var Arr,     Labels: TImageArray;
    Counts: TDWordArray;
begin
  // два отдельных чёрных блока 2x2
  MakeBWPattern(Arr, 10, 10,
    '..##....##;' +
    '..##....##;' +
    '..........;' +
    '..........;' +
    '..........;' +
    '..........;' +
    '..........;' +
    '..........;' +
    '..........;' +
    '..........');
  Labels := CreateLabelsTImageArray(Arr);
  Counts := CreateLabelsCountArray(Labels);
  CheckEq(Length(Counts), 3, 'labels: maxL+1 = 3 for 2 components');
  CheckEq(Counts[1], 4, 'first component size 4');
end;

procedure TestCompare;
var A, B: TImageArray;
begin
  MakeBWPattern(A, 8, 8, '##......;##......;........;........;........;........;........;........');
  MakeBWPattern(B, 8, 8, '##......;##......;........;........;........;........;........;........');
  Check(CompareTImageArray(A, B) = 1.0, 'CompareTImageArray identical = 1.0');
  MakeBWPattern(B, 8, 8, '##......;##......;.##.....;........;........;........;........;........');
  Check(CompareTImageArray(A, B) < 1.0, 'CompareTImageArray different < 1.0');
end;

procedure TestGlyphs;
var Tpl: TSizeSymbolsArray;
    G: TImageArray;
    Rows: TGlyphRows;
begin
  G := GlyphSymbolToArray('A', 12, 'Tahoma', []);
  Check(Length(G) >= 32, 'glyph canvas rows (font glyph height)');
  Rows := GlyphRows('8');
  CheckEq(Length(Rows[0]), cGlyphCols, 'glyph rows width');
  Tpl := CreateTSizeSymbolsArrayFromStr('1234567890ABCEHKMOPTXY');
  CheckEq(Length(Tpl[s32]), 22, 'templates count s32');
  CheckEq(Length(Tpl[s32][0].img), 32, 'template s32 size');
  CheckEq(Length(Tpl[s32][0].img[0]), 32, 'template s32 size cols');
end;

procedure TestBmpRoundTrip;
var Src, Dst: TImageArray;
    G: TImageArray;
    i: Integer;
begin
  G := GlyphSymbolToArray('B', 12, 'Tahoma', []);
  Src := G;
  ArrayToBmp(Src, 'tmp_rt.bmp');
  Dst := BmpLoadToArray('tmp_rt.bmp');
  CheckEq(Length(Dst), Length(Src), 'bmp roundtrip rows');
  if (Length(Dst) = Length(Src)) and (Length(Dst) > 0) and
     (Length(Dst[0]) = Length(Src[0])) then begin
    for i := 0 to High(Src) do
      if not CompareMem(@Dst[i, 0], @Src[i, 0], Length(Src[i])) then begin
        Check(False, 'bmp roundtrip pixels differ at row ' + IntToStr(i));
        Exit;
      end;
    Check(True, 'bmp roundtrip pixels identical');
  end;
  DeleteFile('tmp_rt.bmp');
end;

procedure TestEndToEnd;
const cCharset = '1234567890ABCEHKMOPTXY';
var Templates: TSizeSymbolsArray;
    Cases: array[0..4] of String;
    Expected: array[0..4] of String;
    CaseIdx, i: Integer;
    ImgArr: TImageArray;
    Th: Byte;
    Res: TSymbolsArray;
    S: String;
begin
  Templates := CreateTSizeSymbolsArrayFromStr(cCharset, 72, 'RoadNumbers', [], True);
  Cases[0] := 'plate0'; Expected[0] := 'A123BE';
  Cases[1] := 'plate1'; Expected[1] := 'H777ME';
  Cases[2] := 'plate2'; Expected[2] := 'K020CX';
  Cases[3] := 'plate3'; Expected[3] := 'A123BE'; // шум
  Cases[4] := 'plate4'; Expected[4] := 'H777ME'; // крупный масштаб
  for CaseIdx := 0 to High(Cases) do begin
    ImgArr := BmpLoadToArray('data' + PathDelim + Cases[CaseIdx] + '.bmp');
    Th := FindTImageArrayBlackThreshold(ImgArr, CountrySettings[RUS].BinarSetting);
    MonochromeToBWTImageArray(ImgArr, Th);
    SetLength(Res, 0);
    try
      Res := RecognizeMainSegmentSymbolsNumberFromBWTImageArray(
               ImgArr, Templates[s32], s32, fBilinearSpline);
    except
      on E: Exception do begin
        Check(False, Cases[CaseIdx] + ': recognition raised: ' + E.Message);
        Continue;
      end;
    end;
    S := '';
    for i := 0 to High(Res) do S := S + Res[i].symbol;
    CheckEqS(S, Expected[CaseIdx], Cases[CaseIdx] + ' recognized');
  end;
end;

procedure TestRUSNoCrash;
var Templates: TSizeSymbolsArray;
    ImgArr: TImageArray;
    Th: Byte;
    Res: TSymbolsArray;
begin
  Templates := CreateTSizeSymbolsArrayFromStr('1234567890ABCEHKMOPCTXY');
  ImgArr := BmpLoadToArray('data' + PathDelim + 'plate0.bmp');
  Th := FindTImageArrayBlackThreshold(ImgArr, CountrySettings[RUS].BinarSetting);
  MonochromeToBWTImageArray(ImgArr, Th);
  SetLength(Res, 0);
  try
    Res := RecognizeRUSNumberFromBWTImageArray(ImgArr, Templates[s16], s16, fBilinearSpline);
    Check(True, 'RecognizeRUSNumberFromBWTImageArray did not crash');
  except
    on E: Exception do
      Check(False, 'RecognizeRUSNumberFromBWTImageArray crashed: ' + E.Message);
  end;
end;

begin
  WriteLn('selfcheck: start');
  TestRoundToByte;
  TestArrayExt;
  TestBinarizeThreshold;
  TestLabels;
  TestCompare;
  TestGlyphs;
  TestBmpRoundTrip;
  TestEndToEnd;
  TestRUSNoCrash;
  WriteLn(Format('selfcheck: %d passed, %d failed', [gPassed, gFailed]));
  if gFailed > 0 then Halt(1);
end.
