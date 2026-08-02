program metrics;
{ Тест метрик распознавания по отчёту runner --dir ... --report out.csv.
  Без фреймворка: печатает отчёт (метрики по полным номерам + per-symbol
  precision/recall/F1) и проверяет пороги-ассерты, код выхода <> 0 при провале.

  Использование:
    metrics <report.csv> [--min-exact N] [--min-f1 M] [--no-assert]

  Правила:
    - учитываются только строки, где файл заканчивается на .png и expected <> ''
      (устойчиво к посторонним дампам .pgm/.bmp/.strip в каталоге данных);
    - посимвольное выравнивание — LCS (динамическое программирование);
    - макропоказатели P/R/F1 усредняются по классам символов
      '1234567890ABCEHKMOPTXY'. }

uses
  SysUtils, Math, StrUtils;

const
  cCharset = '1234567890ABCEHKMOPTXY';

type
  TCounts = array[1..Length(cCharset)] of Int64;

var
  gCSVPath: String;
  gMinExact: Integer;
  gMinF1: Double;
  gAssert: Boolean;
  gFailed: Integer;

function SymIndex(c: Char): Integer;
var i: Integer;
begin
  Result := -1;
  for i := 1 to Length(cCharset) do
    if cCharset[i] = c then begin
      Result := i;
      Exit;
    end;
end;

procedure ParseRow(const Line: String; out FName, Expected, Got: String;
                   out ExactOk, SeriesOk, RegionOk: Boolean);
const cMaxFld = 6;
var Fields: array[0..cMaxFld - 1] of String;
    fld, i, start: Integer;
begin
  start := 1;
  fld := 0;
  for i := 1 to Length(Line) + 1 do begin
    if (i > Length(Line)) or (Line[i] = ',') then begin
      if fld < cMaxFld then Fields[fld] := Copy(Line, start, i - start);
      Inc(fld);
      start := i + 1;
    end;
  end;
  FName := Fields[0];
  Expected := Fields[1];
  Got := Fields[2];
  ExactOk := (fld > 3) and (Fields[3] = '1');
  SeriesOk := (fld > 4) and (Fields[4] = '1');
  RegionOk := (fld > 5) and (Fields[5] = '1');
end;

// Накопление TP/FP/FN по классам в результате LCS-выравнивания Got vs Expected.
procedure AlignAndAccumulate(const Got, Expected: String;
                             var TP, FP, FN: TCounts);
var n, m, i, j, k: Integer;
    dp: array of array of Integer;
begin
  n := Length(Got);
  m := Length(Expected);
  SetLength(dp, n + 1, m + 1);
  for i := 1 to n do
    for j := 1 to m do begin
      dp[i, j] := Max(Max(dp[i - 1, j], dp[i, j - 1]), dp[i - 1, j - 1] + Ord(Got[i] = Expected[j]));
    end;
  i := n;
  j := m;
  while (i > 0) and (j > 0) do begin
    if (Got[i] = Expected[j]) and (dp[i, j] = dp[i - 1, j - 1] + 1) then begin
      k := SymIndex(Got[i]);
      if k > 0 then Inc(TP[k]);
      Dec(i);
      Dec(j);
    end else if dp[i, j] = dp[i - 1, j] then begin
      k := SymIndex(Got[i]);
      if k > 0 then Inc(FP[k]);
      Dec(i);
    end else begin
      k := SymIndex(Expected[j]);
      if k > 0 then Inc(FN[k]);
      Dec(j);
    end;
  end;
  while i > 0 do begin
    k := SymIndex(Got[i]);
    if k > 0 then Inc(FP[k]);
    Dec(i);
  end;
  while j > 0 do begin
    k := SymIndex(Expected[j]);
    if k > 0 then Inc(FN[k]);
    Dec(j);
  end;
end;

procedure Fail(const Msg: String);
begin
  Inc(gFailed);
  WriteLn('FAIL: ' + Msg);
end;

procedure Run;
var F: TextFile;
    Line, FName, Expected, Got: String;
    ExactOk, SeriesOk, RegionOk: Boolean;
    TP, FP, FN: TCounts;
    L8Tot, L9Tot, L8Exact, L9Exact, LOther: Int64;
    Total, ExpectedCnt, NonEmpty, ExactCnt, SeriesCnt, RegionCnt: Int64;
    CharTotal, CharOk, n, i, j, k: Int64;
    MissShort, MissLong, MissLenOk: Int64;
    SumTP, SumFP, SumFN: Int64;
    MacroP, MacroR, MacroF1: Double;
begin
  Total := 0; ExpectedCnt := 0; NonEmpty := 0; ExactCnt := 0;
  SeriesCnt := 0; RegionCnt := 0; CharTotal := 0; CharOk := 0;
  MissShort := 0; MissLong := 0; MissLenOk := 0;
  L8Tot := 0; L9Tot := 0; L8Exact := 0; L9Exact := 0; LOther := 0;
  for i := 1 to Length(cCharset) do begin
    TP[i] := 0; FP[i] := 0; FN[i] := 0;
  end;

  AssignFile(F, gCSVPath);
  try
    Reset(F);
  except
    on E: Exception do begin
      WriteLn('ERROR: cannot open ' + gCSVPath + ': ' + E.Message);
      Halt(2);
    end;
  end;
  while not Eof(F) do begin
    ReadLn(F, Line);
    if Line = '' then Continue;
    ParseRow(Line, FName, Expected, Got, ExactOk, SeriesOk, RegionOk);
    if (FName = 'file') or (LowerCase(ExtractFileExt(FName)) <> '.png') or (Expected = '') then
      Continue;
    Inc(Total);
    Inc(ExpectedCnt);
    if Got <> '' then Inc(NonEmpty);
    n := Length(Expected);
    if Length(Got) > n then Inc(CharTotal, Length(Got))
    else Inc(CharTotal, n);
    for i := 1 to Min(Length(Got), n) do
      if Got[i] = Expected[i] then Inc(CharOk);

    if ExactOk then begin
      Inc(ExactCnt);
      Inc(SeriesCnt);
      Inc(RegionCnt);
    end else begin
      if (Length(Got) >= 6) and (LeftStr(Got, 6) = LeftStr(Expected, 6)) then Inc(SeriesCnt);
      if (Length(Got) >= n - 6) and (RightStr(Got, n - 6) = RightStr(Expected, n - 6)) then Inc(RegionCnt);
    end;

    if n = 8 then begin
      Inc(L8Tot);
      if ExactOk then Inc(L8Exact);
    end else if n = 9 then begin
      Inc(L9Tot);
      if ExactOk then Inc(L9Exact);
    end else Inc(LOther);

    if Length(Got) = n then begin
      if not ExactOk then Inc(MissLenOk);
    end else if Length(Got) < n then Inc(MissShort)
    else Inc(MissLong);

    AlignAndAccumulate(Got, Expected, TP, FP, FN);
  end;
  CloseFile(F);

  WriteLn(Format('== %s ==', [gCSVPath]));
  WriteLn(Format('files with expected: %d   non-empty: %d (%.2f%%)',
    [ExpectedCnt, NonEmpty, 100.0 * NonEmpty / ExpectedCnt]));
  WriteLn(Format('exact     = %d (%.2f%%)', [ExactCnt, 100.0 * ExactCnt / ExpectedCnt]));
  WriteLn(Format('series_ok = %d (%.2f%%)', [SeriesCnt, 100.0 * SeriesCnt / ExpectedCnt]));
  WriteLn(Format('region_ok = %d (%.2f%%)', [RegionCnt, 100.0 * RegionCnt / ExpectedCnt]));
  WriteLn(Format('char_acc  = %.2f%% (%d/%d)', [100.0 * CharOk / CharTotal, CharOk, CharTotal]));
  WriteLn(Format('misses: len-ok=%d  short=%d  long=%d', [MissLenOk, MissShort, MissLong]));
  WriteLn(Format('by length: 8=%d/%d (%.2f%%)  9=%d/%d (%.2f%%)  other=%d',
    [L8Exact, L8Tot, 100.0 * L8Exact / L8Tot,
     L9Exact, L9Tot, 100.0 * L9Exact / L9Tot, LOther]));
  WriteLn;
  WriteLn(Format('%3s %6s %6s %6s %8s %8s', ['sym', 'TP', 'FP', 'FN', 'P%', 'R%']));
  SumTP := 0; SumFP := 0; SumFN := 0;
  for i := 1 to Length(cCharset) do begin
    Inc(SumTP, TP[i]);
    Inc(SumFP, FP[i]);
    Inc(SumFN, FN[i]);
    MacroP := 100.0 * TP[i] / (TP[i] + FP[i]);
    MacroR := 100.0 * TP[i] / (TP[i] + FN[i]);
    WriteLn(Format('%3s %6d %6d %6d %8.2f %8.2f', [cCharset[i], TP[i], FP[i], FN[i], MacroP, MacroR]));
  end;
  MacroP := 100.0 * SumTP / (SumTP + SumFP);
  MacroR := 100.0 * SumTP / (SumTP + SumFN);
  MacroF1 := 100.0 * 2 * SumTP / (2 * SumTP + SumFP + SumFN);
  WriteLn;
  WriteLn(Format('macro P = %.2f%%  macro R = %.2f%%  macro F1 = %.2f%%',
    [MacroP, MacroR, MacroF1]));

  if gAssert then begin
    if ExactCnt < gMinExact then
      Fail(Format('exact=%d < %d', [ExactCnt, gMinExact]))
    else
      WriteLn(Format('PASS: exact=%d >= %d', [ExactCnt, gMinExact]));
    if MacroF1 < gMinF1 then
      Fail(Format('macro F1=%.2f < %.2f', [MacroF1, gMinF1]))
    else
      WriteLn(Format('PASS: macro F1=%.2f >= %.2f', [MacroF1, gMinF1]));
  end;
end;

var i: Integer;
begin
  gAssert := True;
  gMinExact := 1241;
  gMinF1 := 85.0;
  gCSVPath := '';
  i := 1;
  while i <= ParamCount do begin
    if ParamStr(i) = '--min-exact' then begin
      Inc(i);
      gMinExact := StrToInt(ParamStr(i));
    end else if ParamStr(i) = '--min-f1' then begin
      Inc(i);
      gMinF1 := StrToFloat(ParamStr(i));
    end else if ParamStr(i) = '--no-assert' then
      gAssert := False
    else if ParamStr(i)[1] <> '-' then
      gCSVPath := ParamStr(i);
    Inc(i);
  end;
  if gCSVPath = '' then begin
    WriteLn('Usage: metrics <report.csv> [--min-exact N] [--min-f1 M] [--no-assert]');
    Halt(2);
  end;
  Run;
  WriteLn(Format('metrics: %s', [IfThen(gFailed > 0, 'FAILED', 'OK')]));
  if gFailed > 0 then Halt(1);
end.
