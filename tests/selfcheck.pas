program selfcheck;
{ Юнит-тесты портированного ядра. Без фреймворка: каждый тест
  вызывает Check(cond, msg), счётчики, выход с кодом <> 0 при провале. }

uses
  Classes, SysUtils, Math,
  ImgLibTypes,
  ImgLibArrayExt,
  ImgLibImpl,
  ImgGlyphs,
  ImgIo;

const
  // Порог точных распознаваний на сэмпле реальных пластин tests/data
  // (по умолчанию 100 изображений). Значение — запас ниже текущего
  // результата, чтобы тест ловил регрессии, а не придирался к шуму.
  gMinSampleExact = 40;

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
{ Сквозное распознавание сэмпла реальных пластин из tests/data.
  Конфиг совпадает с бенчмарком (runner --dir): бинаризация otsu без
  ограничений, шаблоны с tmplthr 252, ресайз akima, грамматика включена.
  Требует точных распознаваний не меньше gMinSampleExact. }
const cCharset = '1234567890ABCEHKMOPTXY';
var Templates: TSizeSymbolsArray;
    R: TSearchRec;
    Sett: TBinarizeSetting;
    FileName, Base, Expected, Got: String;
    ImgArr: TImageArray;
    Th: Byte;
    Res, Res2: TSymbolsArray;
    Segs: TSymbolSegmentationArray;
    i, Exact, Total: Integer;
    Bad: TStringList;
begin
  Templates := CreateTSizeSymbolsArrayFromStr(cCharset, 72, 'RoadNumbers', [], False);
  MonochromeToBWTSymbolsArray(Templates[s32], 252);
  Sett := CountrySettings[RUS].BinarSetting;
  Sett.FilterType := fOtsu;
  Sett.MinThreshold := 0;
  Sett.MaxThreshold := 255;
  Exact := 0;
  Total := 0;
  Bad := TStringList.Create;
  try
    if FindFirst('data' + PathDelim + '*.png', faAnyFile, R) = 0 then begin
      repeat
        if (R.Name = '.') or (R.Name = '..') then Continue;
        FileName := 'data' + PathDelim + R.Name;
        Base := ChangeFileExt(FileName, '');
        Expected := '';
        if FileExists(Base + '.expected') then
          with TStringList.Create do begin
            try
              LoadFromFile(Base + '.expected');
              if Count > 0 then Expected := Trim(Strings[0]);
            finally
              Free;
            end;
          end;
        Inc(Total);
        ImgArr := ImageLoadToArray(FileName);
        Th := FindTImageArrayBlackThreshold(ImgArr, Sett);
        MonochromeToBWTImageArray(ImgArr, Th);
        SetLength(Res, 0);
        SetLength(Segs, 0);
        try
          Res := RecognizeMainSegmentSymbolsNumberFromBWTImageArrayEx(
                   ImgArr, Templates[s32], s32, fBiakimaSpline, RUS, Segs, True);
          if Length(Res) < CountrySettings[RUS].MinSymbols then begin
            // повтор с обрезкой до платы (как runner RecognizeImageToText)
            ImgArr := ImageLoadToArray(FileName);
            Th := FindTImageArrayBlackThreshold(ImgArr, Sett);
            MonochromeToBWTImageArray(ImgArr, Th);
            SetLength(Res2, 0);
            SetLength(Segs, 0);
            Res2 := RecognizeMainSegmentSymbolsNumberFromBWTImageArrayEx(
                      ImgArr, Templates[s32], s32, fBiakimaSpline, RUS, Segs, True, True);
            if Length(Res2) > Length(Res) then Res := Res2;
          end;
        except
          on E: Exception do begin
            Bad.Add(R.Name + ': recognition raised: ' + E.Message);
            Continue;
          end;
        end;
        Got := '';
        for i := 0 to High(Res) do
          if (Res[i].symbol <> ' ') and (Res[i].symbol <> #9) then
            Got := Got + Res[i].symbol;
        if Got = Expected then Inc(Exact)
        else Bad.Add(Format('%s: got="%s" expected="%s"', [R.Name, Got, Expected]));
      until FindNext(R) <> 0;
      FindClose(R);
    end;
    Check(Total >= 50, Format('sample: %d пластин найдено в tests/data', [Total]));
    for i := 0 to Bad.Count - 1 do
      if i < 20 then WriteLn('  ' + Bad[i]);
    Check(Exact >= gMinSampleExact,
          Format('sample: exact=%d/%d (минимум %d)', [Exact, Total, gMinSampleExact]));
    WriteLn(Format('sample: exact=%d/%d, ошибок=%d', [Exact, Total, Bad.Count]));
  finally
    Bad.Free;
  end;
end;

procedure TestRUSNoCrash;
var Templates: TSizeSymbolsArray;
    ImgArr: TImageArray;
    Th: Byte;
    Res: TSymbolsArray;
    R: TSearchRec;
    FileName: String;
begin
  Templates := CreateTSizeSymbolsArrayFromStr('1234567890ABCEHKMOPCTXY');
  FileName := 'data' + PathDelim + 'plate0.bmp';
  if FindFirst('data' + PathDelim + '*.png', faAnyFile, R) = 0 then begin
    FileName := 'data' + PathDelim + R.Name;
    FindClose(R);
  end;
  ImgArr := ImageLoadToArray(FileName);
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
