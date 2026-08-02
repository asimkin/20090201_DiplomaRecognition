program prep_dataset;
{ Генерация .expected-файлов для датасета autoriaNumberplateOcrRu.
  Использование:
    prep_dataset <dataset-root> [--write]

  Для каждого изображения <root>/<split>/img/*.png ищет аннотацию
  <root>/<split>/ann/<basename>.json, извлекает "description" и печатает
  строку "OK <image> = <desc>" (или "NOANN <image>" / "NOIMG <json>").
  С флагом --write записывает файл <image>.expected рядом с изображением.
  Выходной код: 0 если все изображения имеют аннотацию, 1 иначе. }

{$mode objfpc}

uses
  Classes, SysUtils,
  fpjson, jsonparser;

var
  Root: String;
  DoWrite: Boolean;
  gMissing: Integer;

function ReadAnnDescription(const AnnPath: String): String;
var J: TJSONData;
    S: TFileStream;
begin
  Result := '';
  S := TFileStream.Create(AnnPath, fmOpenRead or fmShareDenyNone);
  try
    J := GetJSON(S);
    try
      Result := J.FindPath('description').AsString;
    finally
      J.Free;
    end;
  finally
    S.Free;
  end;
end;

procedure ProcessImage(const ImgPath: String);
var AnnPath: String;
    Desc: String;
    Base: String;
    Dir: String;
begin
  Base := ChangeFileExt(ExtractFileName(ImgPath), '');
  Dir := ExcludeTrailingPathDelimiter(ExtractFilePath(ImgPath));
  AnnPath := ExtractFilePath(Dir) + 'ann' + DirectorySeparator + Base + '.json';
  if not FileExists(AnnPath) then begin
    WriteLn('NOANN ' + ImgPath);
    Inc(gMissing);
    Exit;
  end;
  try
    Desc := Trim(ReadAnnDescription(AnnPath));
  except
    on E: Exception do begin
      WriteLn('ERR ' + ImgPath + ' ' + E.Message);
      Inc(gMissing);
      Exit;
    end;
  end;
  if Desc = '' then begin
    WriteLn('NODESC ' + ImgPath);
    Inc(gMissing);
    Exit;
  end;
  if DoWrite then begin
    with TStringList.Create do begin
      try
        Add(Desc);
        SaveToFile(ChangeFileExt(ImgPath, '.expected'));
      finally
        Free;
      end;
    end;
  end;
  WriteLn('OK ' + ImgPath + ' = ' + Desc);
end;

procedure WalkDir(const ADir: String);
var R: TSearchRec;
    Full: String;
begin
  if FindFirst(ADir + DirectorySeparator + '*', faAnyFile, R) = 0 then begin
    repeat
      if (R.Name = '.') or (R.Name = '..') then Continue;
      Full := ADir + DirectorySeparator + R.Name;
      if (R.Attr and faDirectory) <> 0 then
        WalkDir(Full)
      else if (LowerCase(ExtractFileExt(R.Name)) = '.png') or
              (LowerCase(ExtractFileExt(R.Name)) = '.jpg') or
              (LowerCase(ExtractFileExt(R.Name)) = '.jpeg') or
              (LowerCase(ExtractFileExt(R.Name)) = '.bmp') then
        ProcessImage(Full);
    until FindNext(R) <> 0;
    FindClose(R);
  end;
end;

begin
  if ParamCount < 1 then begin
    WriteLn('Usage: prep_dataset <dataset-root> [--write]');
    Halt(2);
  end;
  Root := ParamStr(1);
  DoWrite := (ParamCount >= 2) and (ParamStr(2) = '--write');
  if not DirectoryExists(Root) then begin
    WriteLn('ERROR: dir not found: ' + Root);
    Halt(2);
  end;
  gMissing := 0;
  WalkDir(Root);
  if gMissing > 0 then begin
    WriteLn('MISSING=' + IntToStr(gMissing));
    Halt(1);
  end;
end.
