program batchtest;
{$apptype console}
uses
  SysUtils, Classes, ImgLibTypes, ImgLibImpl, ImgIo;

var
  Templates: TSizeSymbolsArray;
  SymSize: TSymbolSize;
  ResizeType: TResizeType;

function RecognizeImageToText(const AFileName: String): String;
var ImgArr: TImageArray;
    Th: Byte;
    Res: TSymbolsArray;
    i: Integer;
begin
  Result := '';
  Templates := CreateTSizeSymbolsArrayFromStr('1234567890ABCEHKMOPTXY');
  ImgArr := ImageLoadToArray(AFileName);
  Th := FindTImageArrayBlackThreshold(ImgArr, CountrySettings[RUS].BinarSetting);
  MonochromeToBWTImageArray(ImgArr, Th);
  Res := RecognizeMainSegmentSymbolsNumberFromBWTImageArray(ImgArr, Templates[SymSize], SymSize, ResizeType);
  for i := 0 to High(Res) do
    if (Res[i].symbol <> ' ') and (Res[i].symbol <> #9) then
      Result := Result + Res[i].symbol;
end;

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
      else if LowerCase(ExtractFileExt(R.Name)) = '.png' then begin
        if Count < High(Files) then begin
          Files[Count] := Full;
          Inc(Count);
        end;
      end;
    until FindNext(R) <> 0;
    FindClose(R);
  end;
end;

var
  Files: array of String;
  Count, i, Limit: Integer;
begin
  Limit := 200;
  SetLength(Files, 500000);
  Count := 0;
  CollectFiles(ParamStr(1), Files, Count);
  if Count > Limit then Count := Limit;
  SymSize := s32;
  ResizeType := fBilinearSpline;
  Templates := CreateTSizeSymbolsArrayFromStr('1234567890ABCEHKMOPTXY');
  WriteLn('templates ready');
  for i := 0 to Count - 1 do begin
    if (i mod 10 = 0) then WriteLn('... ' + IntToStr(i) + '/' + IntToStr(Count));
    WriteLn(IntToStr(i) + ' ' + ExtractFileName(Files[i]) + ' -> ' + RecognizeImageToText(Files[i]));
  end;
end.
