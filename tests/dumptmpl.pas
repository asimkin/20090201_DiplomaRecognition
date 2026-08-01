program dumptmpl;
uses
  SysUtils, ImgLibTypes, ImgLibImpl;

function BlackCount(const A: TImageArray): Integer;
var i, j: Integer;
begin
  Result := 0;
  for i := 0 to High(A) do
    for j := 0 to High(A[i]) do
      if A[i, j] = 0 then Inc(Result);
end;

function EqualImg(const A, B: TImageArray): Boolean;
var i, j: Integer;
begin
  Result := False;
  if (Length(A) <> Length(B)) then Exit;
  for i := 0 to High(A) do begin
    if Length(A[i]) <> Length(B[i]) then Exit;
    for j := 0 to High(A[i]) do
      if A[i, j] <> B[i, j] then Exit;
  end;
  Result := True;
end;

var
  T1, T2: TSizeSymbolsArray;
  S: TSymbolSize;
  k: Integer;
  Chars: String;
  AllSame: Boolean;
begin
  Chars := '1234567890ABCEHKMOPTXY';
  T1 := CreateTSizeSymbolsArrayFromStr(Chars);
  T2 := CreateTSizeSymbolsArrayFromStr(Chars);
  AllSame := True;
  for S := Low(TSymbolSize) to High(TSymbolSize) do begin
    WriteLn('--- size ' + IntToStr(tGetTSymbolSize(S)));
    for k := 0 to High(T1[S]) do begin
      if not EqualImg(T1[S][k].img, T2[S][k].img) then AllSame := False;
      if EqualImg(T1[S][k].img, T2[S][k].img) then
        WriteLn(Format('%s: %dx%d black=%d', [T1[S][k].symbol, Length(T1[S][k].img), Length(T1[S][k].img[0]), BlackCount(T1[S][k].img)]))
      else
        WriteLn(Format('%s: %dx%d black=%d  <-- DIFF', [T1[S][k].symbol, Length(T1[S][k].img), Length(T1[S][k].img[0]), BlackCount(T1[S][k].img)]));
    end;
  end;
  if AllSame then WriteLn('all templates deterministic within process: TRUE')
  else WriteLn('all templates deterministic within process: FALSE');
end.
