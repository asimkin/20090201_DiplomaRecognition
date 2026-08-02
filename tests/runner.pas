program runner;
{ CLI-раннер распознавания номеров.
  Использование:
    runner <image.bmp> [--rus|--main] [--size 16|32|8] [--resize average|bilinear|bicubic|akima] [--dump]
    runner --dir <path> [--rus|--main] [--size 16|32|8] [--resize ...] [--report out.csv]

  Поведение по умолчанию повторяет дефолты оригинала:
    --main (главный сегмент), размер шаблонов 16, билинейный сплайн.
  Одиночный режим выводит распознанный номер; код возврата 0.
  Пакетный режим --dir рекурсивно обходит каталог, ищет изображения
  (png/jpg/jpeg/bmp/pgm), рядом с каждым ожидает файл <имя>.expected с
  эталонным номером, считает метрики и печатает сводку. }

uses
  Classes, SysUtils, StrUtils, Math, BaseUnix,
  ImgLibTypes,
  ImgLibImpl,
  ImgIo;

var
  FileName: String;
  UseRUS: Boolean;
  SymSize: TSymbolSize;
  ResizeType: TResizeType;
  Dump: Boolean;
  DirMode: Boolean;
  ReportFile: String;
  Limit: Integer;
  SlowMs: Int64;
  BwFilter: TBWFilterType;
  TmplBwFilter: TBWFilterType;
  BwMinThr, BwMaxThr: Byte;
  TmplThr: Integer;
  GrammarOn: Boolean;
  Diag: Boolean;
  DumpTmpl: Boolean;
  ErodeFirst: Boolean;

const
  cLimitReportPath = '/tmp/plates_runner_current.txt'; // --limit: текущий обрабатываемый файл

procedure Usage;
begin
  WriteLn('Usage: runner <image> [--rus|--main] [--size 16|32|8]');
  WriteLn('            [--resize average|bilinear|bicubic|akima] [--dump]');
  WriteLn('            [--bw otsu|blackmass|findmin] [--bwclamp off|mid|wide]');
  WriteLn('            [--tmplbw findmin|otsu|blackmass] [--tmplthr N]');
  WriteLn('            [--nogrammar] [--diag] [--dumptmpl]');
  WriteLn('       runner --dir <path> [options] [--report out.csv]');
  WriteLn('Defaults: bw=otsu bwclamp=off tmplbw=findmin tmplthr=0 size=32 resize=bilinear');
  Halt(2);
end;

procedure ParseArgs;
var i: Integer;
begin
  if ParamCount < 1 then Usage;
  UseRUS := False;
  SymSize := s16;
  ResizeType := fBilinearSpline;
  Dump := False;
  DirMode := False;
  ReportFile := '';
  Limit := 0;
  SlowMs := 0;
  BwFilter := fOtsu;
  TmplBwFilter := fFindMin;
  BwMinThr := 0;
  BwMaxThr := 255;
  TmplThr := 0;
  GrammarOn := True;
  Diag := False;
  DumpTmpl := False;
  ErodeFirst := False;
  i := 1;
  if ParamStr(1) = '--dir' then begin
    DirMode := True;
    Inc(i);
    if i > ParamCount then Usage;
    FileName := ParamStr(i);
    Inc(i);
  end;
  while i <= ParamCount do begin
    if ParamStr(i) = '--rus' then UseRUS := True
    else if ParamStr(i) = '--main' then UseRUS := False
    else if ParamStr(i) = '--size' then begin
      Inc(i);
      if ParamStr(i) = '64' then SymSize := s64
      else if ParamStr(i) = '32' then SymSize := s32
      else if ParamStr(i) = '16' then SymSize := s16
      else if ParamStr(i) = '8' then SymSize := s8
      else Usage;
    end
    else if ParamStr(i) = '--resize' then begin
      Inc(i);
      if ParamStr(i) = 'average' then ResizeType := fAverageArea
      else if ParamStr(i) = 'bilinear' then ResizeType := fBilinearSpline
      else if ParamStr(i) = 'bicubic' then ResizeType := fBicubicSpline
      else if ParamStr(i) = 'akima' then ResizeType := fBiakimaSpline
      else Usage;
    end
    else if ParamStr(i) = '--dump' then Dump := True
    else if ParamStr(i) = '--report' then begin
      Inc(i);
      if i > ParamCount then Usage;
      ReportFile := ParamStr(i);
    end
    else if ParamStr(i) = '--limit' then begin
      Inc(i);
      if i > ParamCount then Usage;
      Limit := StrToIntDef(ParamStr(i), 0);
    end
    else if ParamStr(i) = '--slow' then begin
      Inc(i);
      if i > ParamCount then Usage;
      SlowMs := StrToIntDef(ParamStr(i), 0);
    end
    else if ParamStr(i) = '--bw' then begin
      Inc(i);
      if ParamStr(i) = 'blackmass' then BwFilter := fBlackMass
      else if ParamStr(i) = 'findmin' then BwFilter := fFindMin
      else if ParamStr(i) = 'otsu' then BwFilter := fOtsu
      else Usage;
    end
    else if ParamStr(i) = '--bwclamp' then begin
      Inc(i);
      if ParamStr(i) = 'mid' then begin BwMinThr := 70;  BwMaxThr := 185; end
      else if ParamStr(i) = 'wide' then begin BwMinThr := 20; BwMaxThr := 235; end
      else if ParamStr(i) = 'off' then begin BwMinThr := 0;  BwMaxThr := 255; end
      else Usage;
    end
    else if ParamStr(i) = '--tmplbw' then begin
      Inc(i);
      if ParamStr(i) = 'blackmass' then TmplBwFilter := fBlackMass
      else if ParamStr(i) = 'findmin' then TmplBwFilter := fFindMin
      else if ParamStr(i) = 'otsu' then TmplBwFilter := fOtsu
      else Usage;
    end
    else if ParamStr(i) = '--tmplthr' then begin
      Inc(i);
      if i > ParamCount then Usage;
      TmplThr := StrToIntDef(ParamStr(i), -1);
      if TmplThr < 0 then Usage;
    end
    else if ParamStr(i) = '--nogrammar' then GrammarOn := False
    else if ParamStr(i) = '--diag' then Diag := True
    else if ParamStr(i) = '--erode' then ErodeFirst := True
    else if ParamStr(i) = '--dumptmpl' then DumpTmpl := True
    else if Copy(ParamStr(i), 1, 2) = '--' then Usage
    else begin
      if (FileName = '') and not DirMode then FileName := ParamStr(i)
      else Usage;
    end;
    Inc(i);
  end;
end;

function SymSizeStr(S: TSymbolSize): String;
begin
  case S of
    s64: Result := '64';
    s32: Result := '32';
    s16: Result := '16';
    s8:  Result := '8';
  end;
end;

function ResizeTypeStr(R: TResizeType): String;
begin
  case R of
    fAverageArea: Result := 'average';
    fBilinearSpline: Result := 'bilinear';
    fBicubicSpline: Result := 'bicubic';
    fBiakimaSpline: Result := 'akima';
  end;
end;

function InputBinarSetting: TBinarizeSetting;
begin
  Result := CountrySettings[RUS].BinarSetting;
  Result.FilterType := BwFilter;
  Result.MaxThreshold := BwMaxThr;
  Result.MinThreshold := BwMinThr;
  if BwFilter = fFindMin then
    Result.SplineType := fAkima;
end;

function BwFilterStrOf(F: TBWFilterType): String;
begin
  case F of
    fBlackMass: Result := 'blackmass';
    fFindMin: Result := 'findmin';
    fOtsu: Result := 'otsu';
  end;
end;

function BwFilterStr: String;
begin
  Result := BwFilterStrOf(BwFilter);
end;

function TmplBwFilterStr: String;
begin
  Result := BwFilterStrOf(TmplBwFilter);
end;

function BuildTemplates: TSizeSymbolsArray;
var S: TSymbolSize;
begin
  if TmplThr > 0 then begin
    Result := CreateTSizeSymbolsArrayFromStr('1234567890ABCEHKMOPTXY', 72, 'RoadNumbers', [], False);
    for S := Low(TSymbolSize) to High(TSymbolSize) do
      MonochromeToBWTSymbolsArray(Result[S], TmplThr);
  end else
    Result := CreateTSizeSymbolsArrayFromStr('1234567890ABCEHKMOPTXY', 72, 'RoadNumbers', [], True, TmplBwFilter);
end;

procedure DumpTemplates(const Templates: TSizeSymbolsArray);
var i, j, k: Integer;
    Line: String;
begin
  WriteLn(Format('templates size=%s tmplbw=%s tmplthr=%d', [SymSizeStr(SymSize), TmplBwFilterStr, TmplThr]));
  for k := 0 to High(Templates[SymSize]) do begin
    WriteLn(Format('=== %s (%dx%d) ===', [Templates[SymSize][k].symbol,
             Length(Templates[SymSize][k].img), Length(Templates[SymSize][k].img[0])]));
    for i := 0 to High(Templates[SymSize][k].img) do begin
      Line := '';
      for j := 0 to High(Templates[SymSize][k].img[i]) do begin
        if Templates[SymSize][k].img[i, j] < 128 then Line := Line + '#'
        else Line := Line + '.';
      end;
      WriteLn(Format('|%s|', [Line]));
    end;
  end;
end;

procedure Recognize;
var Templates: TSizeSymbolsArray;
    ImgArr, BinArr: TImageArray;
    Th: Byte;
    Res: TSymbolsArray;
    i: Integer;
    Text: String;
begin
  if not FileExists(FileName) then begin
    WriteLn('ERROR: file not found: ' + FileName);
    Halt(2);
  end;
  Templates := BuildTemplates;
  ImgArr := ImageLoadToArray(FileName);
  Th := FindTImageArrayBlackThreshold(ImgArr, InputBinarSetting);
  MonochromeToBWTImageArray(ImgArr, Th);
  BinArr := ImgArr;
  if Dump then begin
    ArrayToBmp(BinArr, ChangeFileExt(FileName, '.bin.bmp'));
    ArrayToPgm(BinArr, ChangeFileExt(FileName, '.bin.pgm'));
  end;
  SetLength(Res, 0);
  if UseRUS then
    Res := RecognizeRUSNumberFromBWTImageArray(BinArr, Templates[SymSize], SymSize, ResizeType)
  else
    Res := RecognizeMainSegmentSymbolsNumberFromBWTImageArray(BinArr, Templates[SymSize], SymSize, ResizeType);
  Text := '';
  for i := 0 to High(Res) do
    if (Res[i].symbol <> ' ') and (Res[i].symbol <> #9) then
      Text := Text + Res[i].symbol;
  if UseRUS then Write('rus') else Write('main');
  WriteLn(Format(' size=%s resize=%s: %s', [SymSizeStr(SymSize), ResizeTypeStr(ResizeType), Text]));
end;

function RecognizeImageToText(const AFileName: String): String;
var Templates: TSizeSymbolsArray;
    ImgArr, BinArr: TImageArray;
    Th: Byte;
    Res, Res2: TSymbolsArray;
    Segs: TSymbolSegmentationArray;
    i: Integer;
begin
  Result := '';
  Templates := BuildTemplates;
  ImgArr := ImageLoadToArray(AFileName);
  Th := FindTImageArrayBlackThreshold(ImgArr, InputBinarSetting);
  MonochromeToBWTImageArray(ImgArr, Th);
  BinArr := ImgArr;
  SetLength(Res, 0);
  if UseRUS then
    Res := RecognizeRUSNumberFromBWTImageArray(BinArr, Templates[SymSize], SymSize, ResizeType)
  else begin
    if ErodeFirst then begin
      StripDenseRows(BinArr, 0.7);
      if Dump then ArrayToPgm(BinArr, ChangeFileExt(FileName, '.strip.pgm'));
    end;
    SetLength(Segs, 0);
    Res := RecognizeMainSegmentSymbolsNumberFromBWTImageArrayEx(BinArr, Templates[SymSize], SymSize, ResizeType, RUS,
                                                                Segs, GrammarOn);
    if Length(Res) < CountrySettings[RUS].MinSymbols then begin
      // повтор с обрезкой изображения до платы, чтобы восстановить регион,
      // потерянный из-за слияния с рамкой/фоном
      ImgArr := ImageLoadToArray(AFileName);
      Th := FindTImageArrayBlackThreshold(ImgArr, InputBinarSetting);
      MonochromeToBWTImageArray(ImgArr, Th);
      BinArr := ImgArr;
      SetLength(Segs, 0);
      Res2 := RecognizeMainSegmentSymbolsNumberFromBWTImageArrayEx(BinArr, Templates[SymSize], SymSize, ResizeType, RUS,
                                                                   Segs, GrammarOn, True);
      if Length(Res2) > Length(Res) then Res := Res2;
    end;
    if (not UseRUS) and (Length(Res) = CountrySettings[RUS].MinSymbols) then begin
      // точечное восстановление потерянного последнего символа региона:
      // crop-retry на результатах длины 8, принимаем только 9-символьное
      // хвостовое продолжение, добавленная цифра которого — near-miss
      // (реальные съеденные цифры распознаются неуверенно, а галлюцинации
      // от шума — уверенно, поэтому hit < cAgreeHits отсекает шум)
      ImgArr := ImageLoadToArray(AFileName);
      Th := FindTImageArrayBlackThreshold(ImgArr, InputBinarSetting);
      MonochromeToBWTImageArray(ImgArr, Th);
      BinArr := ImgArr;
      SetLength(Segs, 0);
      Res2 := RecognizeMainSegmentSymbolsNumberFromBWTImageArrayEx(BinArr, Templates[SymSize], SymSize, ResizeType, RUS,
                                                                   Segs, GrammarOn, True);
      if Length(Res2) = Length(Res) + 1 then begin
        i := 0;
        while (i < Length(Res)) and (Res[i].symbol = Res2[i].symbol) do Inc(i);
        if (i = Length(Res)) and (Res2[High(Res2)].hit < cAgreeHits) then Res := Res2;
      end;
    end;
  end;
  for i := 0 to High(Res) do
    if (Res[i].symbol <> ' ') and (Res[i].symbol <> #9) then
      Result := Result + Res[i].symbol;
end;

procedure DiagRecognize;
var Templates: TSizeSymbolsArray;
    ImgArr, BinArr: TImageArray;
    Th: Byte;
    Res: TSymbolsArray;
    Segs: TSymbolSegmentationArray;
    All: TSymbolsArray;
    i, j, k: Integer;
    Line: String;
begin
  if not FileExists(FileName) then begin
    WriteLn('ERROR: file not found: ' + FileName);
    Halt(2);
  end;
  Templates := BuildTemplates;
  ImgArr := ImageLoadToArray(FileName);
  Th := FindTImageArrayBlackThreshold(ImgArr, InputBinarSetting);
  MonochromeToBWTImageArray(ImgArr, Th);
  BinArr := ImgArr;
  SetLength(Segs, 0);
  Res := RecognizeMainSegmentSymbolsNumberFromBWTImageArrayEx(BinArr, Templates[SymSize], SymSize, ResizeType, RUS,
                                                              Segs, GrammarOn);
  WriteLn(Format('diag: %s  ->  "%s"', [FileName, RecognizeImageToText(FileName)]));
  for i := 0 to High(Segs) do begin
    WriteLn(Format('--- symbol %d (center=%d) -> "%s" (N=%d)', [i + 1, Segs[i].Position, Res[i].symbol, Length(Res)]));
    All := FindAllCompareWithTSymbolsArray(Segs[i].Img, Templates[SymSize]);
    for j := 0 to Min(2, High(All)) do
      WriteLn(Format('    %s: %.3f', [All[j].symbol, All[j].hit]));
    for j := 0 to High(Segs[i].Img) do begin
      Line := '';
      for k := 0 to High(Segs[i].Img[j]) do begin
        if Segs[i].Img[j, k] < 128 then Line := Line + '#'
        else Line := Line + '.';
      end;
      WriteLn(Format('    |%s|', [Line]));
    end;
  end;
end;

function IsImageExt(const Ext: String): Boolean;
begin
  Result := (Ext = '.png') or (Ext = '.jpg') or (Ext = '.jpeg')
         or (Ext = '.bmp') or (Ext = '.pgm');
end;

function ModeStr: String;
begin
  if UseRUS then Result := 'rus' else Result := 'main';
end;

function PercentOf(N, D: Int64): Double;
begin
  if D = 0 then Result := 0.0
  else Result := 100.0 * N / D;
end;

function CharPerc(N, D: Int64): Double;
begin
  if D = 0 then Result := 0.0
  else Result := 100.0 * N / D;
end;

function ReadFileToString(const AFileName: String): String;
var S: TFileStream;
    i: Integer;
begin
  Result := '';
  for i := 1 to 8 do begin
    try
      S := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
      try
        SetLength(Result, S.Size);
        if S.Size > 0 then S.ReadBuffer(Result[1], S.Size);
      finally
        S.Free;
      end;
      Exit;
    except
      on E: EFOpenError do begin
        if i = 8 then raise;
        fpSleep(1);
      end;
    end;
  end;
end;

function RecognizeWithRetry(const FName: String): String;
var i: Integer;
begin
  Result := '';
  for i := 1 to 8 do begin
    try
      Result := Trim(RecognizeImageToText(FName));
      Exit;
    except
      on E: Exception do begin
        if not (E is EFOpenError) then begin
          WriteLn(StdErr, Format('FAIL %s: %s', [FName, E.Message]));
          Exit;
        end;
        if i = 8 then
          WriteLn(StdErr, Format('FAIL %s: %s', [FName, E.Message]));
        fpSleep(1);
      end;
    end;
  end;
end;

var
  gTotal, gExpected, gNonEmpty, gExact, gSeriesOk, gRegionOk: Int64;
  gCharTotal, gCharOk: Int64;
  gLastMs: Int64;
  gCsv: TextFile;
  gCsvOpen: Boolean;

procedure CollectFiles(const ADir: String; var Files: array of String; var Count: Integer);
var R: TSearchRec;
    Full: String;
begin
  if FindFirst(ADir + DirectorySeparator + '*', faAnyFile, R) = 0 then begin
    repeat
      if (R.Name = '.') or (R.Name = '..') then Continue;
      Full := ADir + DirectorySeparator + R.Name;
      if (R.Attr and faDirectory) <> 0 then
        CollectFiles(Full, Files, Count)
      else if IsImageExt(LowerCase(ExtractFileExt(R.Name))) then begin
        if Count < High(Files) then begin
          Files[Count] := Full;
          Inc(Count);
        end;
      end;
    until FindNext(R) <> 0;
    FindClose(R);
  end;
end;

procedure RunDir;
const cMaxFiles = 200000;
var Files: array of String;
    Count, i: Integer;
    Expected: String;
    Got: String;
    n: Integer;
begin
  if not DirectoryExists(FileName) then begin
    WriteLn('ERROR: dir not found: ' + FileName);
    Halt(2);
  end;
  SetLength(Files, cMaxFiles);
  Count := 0;
  CollectFiles(FileName, Files, Count);
  gTotal := 0; gExpected := 0; gNonEmpty := 0; gExact := 0; gSeriesOk := 0; gRegionOk := 0;
  gCharTotal := 0; gCharOk := 0;
  gLastMs := 0;
  gCsvOpen := False;
  if ReportFile <> '' then begin
    AssignFile(gCsv, ReportFile);
    Rewrite(gCsv);
    WriteLn(gCsv, 'file,expected,got,exact,series,region');
    gCsvOpen := True;
  end;
  for i := 0 to Count - 1 do begin
    if (i mod 100 = 0) and (i > 0) then
      WriteLn(Format('... %d/%d processed', [i, Count]));
    if Limit > 0 then begin
      with TStringList.Create do begin
        try
          Add(Files[i]);
          SaveToFile(cLimitReportPath);
        finally
          Free;
        end;
      end;
      if i + 1 >= Limit then Break;
    end;
    Expected := '';
    if FileExists(ChangeFileExt(Files[i], '.expected')) then begin
      Expected := Trim(ReadFileToString(ChangeFileExt(Files[i], '.expected')));
      Inc(gExpected);
    end;
    Got := '';
    if SlowMs > 0 then begin
      WriteLn(StdErr, '> ' + Files[i]);
      gLastMs := GetTickCount64;
    end;
    Got := RecognizeWithRetry(Files[i]);
    if SlowMs > 0 then gLastMs := GetTickCount64 - gLastMs;
    Inc(gTotal);
    if Got <> '' then Inc(gNonEmpty);
    if (Expected <> '') then begin
      n := Length(Expected);
      if (Got = Expected) then begin
        Inc(gExact);
        Inc(gSeriesOk);
        Inc(gRegionOk);
      end else begin
        if (Length(Got) >= 6) and (LeftStr(Got, 6) = LeftStr(Expected, 6)) then Inc(gSeriesOk);
        if (Length(Got) >= n - 6) and (RightStr(Got, n - 6) = RightStr(Expected, n - 6)) then Inc(gRegionOk);
      end;
      if Length(Got) > n then gCharTotal := gCharTotal + Length(Got)
      else gCharTotal := gCharTotal + n;
      for n := 1 to Min(Length(Got), Length(Expected)) do
        if Got[n] = Expected[n] then Inc(gCharOk);
    end;
    if gCsvOpen then
      WriteLn(gCsv, ExtractRelativePath(FileName, Files[i]) + ',' + Expected + ',' + Got +
               ',' + IntToStr(Ord(Got = Expected)) + ',' + IntToStr(Ord((Expected <> '') and (Length(Got) >= 6) and (LeftStr(Got, 6) = LeftStr(Expected, 6)))) +
               ',' + IntToStr(Ord((Expected <> '') and (Length(Got) >= Length(Expected) - 6) and (RightStr(Got, Length(Expected) - 6) = RightStr(Expected, Length(Expected) - 6)))));
    if SlowMs > 0 then begin
      if gLastMs > SlowMs then
        WriteLn(StdErr, Format('SLOW %dms %s', [gLastMs, Files[i]]));
      gLastMs := 0;
    end;
  end;
  if gCsvOpen then CloseFile(gCsv);
  WriteLn(Format('config: %s size=%s resize=%s bw=%s clamp=[%d,%d] tmplbw=%s tmplthr=%d grammar=%s', [ModeStr, SymSizeStr(SymSize), ResizeTypeStr(ResizeType), BwFilterStr, BwMinThr, BwMaxThr, TmplBwFilterStr, TmplThr, BoolToStr(GrammarOn, True)]));
  WriteLn(Format('total=%d expected=%d', [gTotal, gExpected]));
  WriteLn(Format('non-empty=%d (%.2f%%)', [gNonEmpty, PercentOf(gNonEmpty, gTotal)]));
  WriteLn(Format('exact=%d (%.2f%%)', [gExact, PercentOf(gExact, gTotal)]));
  WriteLn(Format('series_ok=%d (%.2f%%)', [gSeriesOk, PercentOf(gSeriesOk, gTotal)]));
  WriteLn(Format('region_ok=%d (%.2f%%)', [gRegionOk, PercentOf(gRegionOk, gTotal)]));
  WriteLn(Format('char_acc=%.2f%% (%d/%d)', [CharPerc(gCharOk, gCharTotal), gCharOk, gCharTotal]));
end;

begin
  ParseArgs;
  if DumpTmpl then begin
    DumpTemplates(BuildTemplates);
    Halt(0);
  end;
  if DirMode then RunDir
  else if Diag then DiagRecognize
  else Recognize;
end.
