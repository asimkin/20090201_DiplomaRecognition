program metrics;
{ Тест метрик распознавания по отчёту runner --dir ... --report out.csv.
  Без фреймворка: печатает отчёт (метрики по полным номерам + per-symbol
  precision/recall/F1) и проверяет пороги-ассерты, код выхода <> 0 при провале.

  Использование:
    metrics <report.csv> [--min-exact N] [--min-accuracy M] [--no-assert]

  Правила:
    - учитываются только строки, где файл заканчивается на .png и expected <> ''
      (устойчиво к посторонним дампам .pgm/.bmp/.strip в каталоге данных);
    - посимвольное выравнивание — LCS (динамическое программирование);
    - per-symbol метрики: precision = TP/(TP+FP), recall = TP/(TP+FN),
      accuracy = (TP+TN)/общее_число_позиций; символы — '1234567890ABCEHKMOPTXY'. }

uses
  SysUtils, Math, StrUtils;

const
  cCharset = '1234567890ABCEHKMOPTXY';

type
  TCounts = array[1..Length(cCharset)] of Int64;

var
  gCSVPath: String;
  gMinExact: Integer;
  gMinAccuracy: Double;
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

// Количество UTF-8 символов (Length считает байты; кириллица занимает 2).
function ULen(const S: String): Integer;
var i: Integer;
begin
  Result := 0;
  i := 1;
  while i <= Length(S) do begin
    Inc(Result);
    if Ord(S[i]) < $80 then Inc(i)
    else if Ord(S[i]) < $E0 then Inc(i, 2)
    else if Ord(S[i]) < $F0 then Inc(i, 3)
    else Inc(i, 4);
  end;
end;

function Pad(const S: String; W: Integer; RightAlign: Boolean): String;
var n: Integer;
begin
  n := ULen(S);
  if n >= W then Result := S
  else if RightAlign then Result := StringOfChar(' ', W - n) + S
  else Result := S + StringOfChar(' ', W - n);
end;

procedure TableSep2;
begin
  WriteLn('+' + StringOfChar('-', 34) + '+' + StringOfChar('-', 24) + '+');
end;

procedure TableRow2(const L, R: String);
begin
  WriteLn('|' + Pad(L, 34, False) + '|' + Pad(R, 24, False) + '|');
end;

procedure SymSep;
begin
  WriteLn('+' + StringOfChar('-', 8) + '+' + StringOfChar('-', 8) + '+' +
          StringOfChar('-', 8) + '+' + StringOfChar('-', 8) + '+' +
          StringOfChar('-', 11) + '+' + StringOfChar('-', 11) + '+' +
          StringOfChar('-', 11) + '+');
end;

procedure SymHeader;
begin
  WriteLn('|' + Pad('Символ', 8, False) + '|' + Pad('TP', 8, True) + '|' +
          Pad('FP', 8, True) + '|' + Pad('FN', 8, True) + '|' +
          Pad('precision', 11, True) + '|' + Pad('recall', 11, True) + '|' +
          Pad('accuracy', 11, True) + '|');
end;

procedure SymRow(const S: String; TP, FP, FN: Int64; Prec, Rec, Acc: Double);
begin
  WriteLn('|' + Pad(S, 8, False) + '|' + Pad(IntToStr(TP), 8, True) + '|' +
          Pad(IntToStr(FP), 8, True) + '|' + Pad(IntToStr(FN), 8, True) + '|' +
          Pad(Format('%.2f%%', [Prec]), 11, True) + '|' +
          Pad(Format('%.2f%%', [Rec]), 11, True) + '|' +
          Pad(Format('%.2f%%', [Acc]), 11, True) + '|');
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
    SumTP, SumFP, SumFN, TotalPos: Int64;
    Precision, Recall, Accuracy: Double;
    Prec, Rec, Acc: Double;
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

  // Итоговые метрики (по выравниванию)
  SumTP := 0; SumFP := 0; SumFN := 0;
  for i := 1 to Length(cCharset) do begin
    Inc(SumTP, TP[i]);
    Inc(SumFP, FP[i]);
    Inc(SumFN, FN[i]);
  end;
  TotalPos := SumTP + SumFP + SumFN;
  if SumTP + SumFP > 0 then Precision := 100.0 * SumTP / (SumTP + SumFP)
  else Precision := 0;
  if SumTP + SumFN > 0 then Recall := 100.0 * SumTP / (SumTP + SumFN)
  else Recall := 0;
  if TotalPos > 0 then Accuracy := 100.0 * SumTP / TotalPos
  else Accuracy := 0;

  Line := 'ОТЧЁТ: ' + gCSVPath;
  WriteLn(StringOfChar('=', ULen(Line) + 6));
  WriteLn('== ' + Line + ' ==');
  WriteLn(StringOfChar('=', ULen(Line) + 6));
  WriteLn;

  WriteLn('ОБЩИЕ МЕТРИКИ (по полным номерам)');
  TableSep2;
  TableRow2('Файлов с эталоном', IntToStr(ExpectedCnt));
  TableRow2('Непустых результатов', Format('%d (%.2f%%)', [NonEmpty, 100.0 * NonEmpty / ExpectedCnt]));
  TableSep2;
  TableRow2('exact — номер целиком', Format('%d (%.2f%%)', [ExactCnt, 100.0 * ExactCnt / ExpectedCnt]));
  TableRow2('series_ok — серия (6 символов)', Format('%d (%.2f%%)', [SeriesCnt, 100.0 * SeriesCnt / ExpectedCnt]));
  TableRow2('region_ok — регион', Format('%d (%.2f%%)', [RegionCnt, 100.0 * RegionCnt / ExpectedCnt]));
  TableRow2('char_acc — посимвольно (позиция)', Format('%.2f%% (%d/%d)', [100.0 * CharOk / CharTotal, CharOk, CharTotal]));
  TableSep2;
  TableRow2('Промахи: длина верна (len-ok)', IntToStr(MissLenOk));
  TableRow2('Промахи: результат короче', IntToStr(MissShort));
  TableRow2('Промахи: результат длиннее', IntToStr(MissLong));
  TableRow2('Длина номера 8', Format('%d/%d (%.2f%%)', [L8Exact, L8Tot, 100.0 * L8Exact / L8Tot]));
  TableRow2('Длина номера 9', Format('%d/%d (%.2f%%)', [L9Exact, L9Tot, 100.0 * L9Exact / L9Tot]));
  if LOther > 0 then TableRow2('Прочая длина', IntToStr(LOther));
  TableSep2;
  TableRow2('precision (точность)', Format('%.2f%%', [Precision]));
  TableRow2('recall (полнота)', Format('%.2f%%', [Recall]));
  TableRow2('accuracy (по выравниванию)', Format('%.2f%% (%d/%d)', [Accuracy, SumTP, TotalPos]));
  TableSep2;
  WriteLn;

  WriteLn('ПОСИМВОЛЬНЫЕ МЕТРИКИ (LCS-выравнивание)');
  SymSep;
  SymHeader;
  SymSep;
  for i := 1 to Length(cCharset) do begin
    if TP[i] + FP[i] > 0 then Prec := 100.0 * TP[i] / (TP[i] + FP[i])
    else Prec := 0;
    if TP[i] + FN[i] > 0 then Rec := 100.0 * TP[i] / (TP[i] + FN[i])
    else Rec := 0;
    if TotalPos > 0 then Acc := 100.0 * (TotalPos - FP[i] - FN[i]) / TotalPos
    else Acc := 0;
    SymRow(cCharset[i], TP[i], FP[i], FN[i], Prec, Rec, Acc);
  end;
  SymSep;
  WriteLn;

  if gAssert then begin
    if ExactCnt < gMinExact then
      Fail(Format('exact=%d < %d', [ExactCnt, gMinExact]))
    else
      WriteLn(Format('OK: exact=%d >= %d', [ExactCnt, gMinExact]));
    if Accuracy < gMinAccuracy then
      Fail(Format('accuracy=%.2f < %.2f', [Accuracy, gMinAccuracy]))
    else
      WriteLn(Format('OK: accuracy=%.2f >= %.2f', [Accuracy, gMinAccuracy]));
  end;
end;

var i: Integer;
begin
  gAssert := True;
  gMinExact := 1241;
  gMinAccuracy := 75.0;
  gCSVPath := '';
  i := 1;
  while i <= ParamCount do begin
    if ParamStr(i) = '--min-exact' then begin
      Inc(i);
      gMinExact := StrToInt(ParamStr(i));
    end else if ParamStr(i) = '--min-accuracy' then begin
      Inc(i);
      gMinAccuracy := StrToFloat(ParamStr(i));
    end else if ParamStr(i) = '--no-assert' then
      gAssert := False
    else if ParamStr(i)[1] <> '-' then
      gCSVPath := ParamStr(i);
    Inc(i);
  end;
  if gCSVPath = '' then begin
    WriteLn('Usage: metrics <report.csv> [--min-exact N] [--min-accuracy M] [--no-assert]');
    Halt(2);
  end;
  Run;
  WriteLn(Format('metrics: %s', [IfThen(gFailed > 0, 'FAILED', 'OK')]));
  if gFailed > 0 then Halt(1);
end.
