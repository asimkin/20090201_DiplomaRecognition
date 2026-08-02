{*******************************************************}
{                                                       }
{      Image Library for Bachelor Diploma Project       }
{               MSTU n.a. Bauman, ICS-1                 }
{              GNU GPL 2009, Simkin A.V.                }
{                                                       }
{*******************************************************}
{   Portable BMP/PNG/PGM IO helpers (FPC port, 2026)     }
{   Replaces the former VCL-based ImgLibImageExt loading  }
{   needed by the console test harness.                   }
{*******************************************************}
unit ImgIo;
 { Портативное чтение/запись изображений без VCL }

interface

  uses
  Classes, SysUtils,
  fpimage, fpreadjpeg, fpreadpng,
  ImgLibTypes;

  // Чтение 24/8 битного BMP (BI_RGB) в TImageArray (градации серого)
  function BmpLoadToArray(FileName: TFileName): TImageArray;
  // Чтение BMP/JPEG/PNG в TImageArray (градации серого), формат по расширению
  function ImageLoadToArray(FileName: TFileName): TImageArray;
  // Сохранение TImageArray в 24 битный BMP
  procedure ArrayToBmp(Arr: TImageArray; FileName: TFileName);
  // Сохранение TImageArray в PGM (для отладки)
  procedure ArrayToPgm(Arr: TImageArray; FileName: TFileName);

implementation

  type
    TByteArr = array of Byte;

  function RoundToByte(Value: Double): Byte;
  begin
    if Value < 0 then Result := 0
    else if Value > 255 then Result := 255
    else Result := Round(Value);
  end; // RoundToByte();

  // Gray = 0.30*R + 0.59*G + 0.11*B (как в оригинальном TColorToGrey)
  function GreyOf(R, G, B: Byte): Byte;
  begin
    Result := RoundToByte(0.30*R + 0.59*G + 0.11*B);
  end; // GreyOf();

  procedure ReadExact(var S: TFileStream; var Buf; Count: LongInt);
  var Read, Total: LongInt;
      P: PByte;
  begin
    Total := 0;
    P := @Buf;
    while Total < Count do begin
      Read := S.Read(P^, Count - Total);
      if Read <= 0 then raise Exception.Create('ImgIo: unexpected end of file');
      Inc(P, Read);
      Inc(Total, Read);
    end;
  end; // ReadExact();

  function BmpLoadToArray(FileName: TFileName): TImageArray;
  var S           : TFileStream;
      Header      : array[0..53] of Byte;
      OffBits, DataOffs : LongInt;
      W, H        : LongInt;
      bpp, Compression : Word;
      RowSize, ImageSize : LongInt;
      Palette     : TByteArr;
      Data        : TByteArr;
      x, y, i, idx: LongInt;
      B, G, R     : Byte;
      PadBytes    : LongInt;
      TopDown     : Boolean;
  begin
    Result := nil;
    S := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
    try
      FillChar(Header, SizeOf(Header), 0);
      ReadExact(S, Header, 54);
      if (Header[0] <> Ord('B')) or (Header[1] <> Ord('M')) then
        raise Exception.Create('ImgIo: not a BMP file: ' + FileName);
      if (Header[14] <> 40) and (Header[14] <> 12) then
        raise Exception.Create('ImgIo: unsupported BMP header (OS/2 and extended not supported): ' + FileName);
      W    := Header[18] or (Header[19] shl 8) or (Header[20] shl 16) or (Header[21] shl 24);
      H    := Header[22] or (Header[23] shl 8) or (Header[24] shl 16) or (Header[25] shl 24);
      TopDown := H < 0;
      if TopDown then H := -H;
      if (W <= 0) or (H <= 0) or (W > 100000) or (H > 100000) then
        raise Exception.Create('ImgIo: bad BMP dimensions: ' + FileName);
      if Header[14] = 40 then begin
        bpp    := Header[28] or (Header[29] shl 8);
        Compression := Header[30] or (Header[31] shl 8);
        DataOffs := Header[10] or (Header[11] shl 8) or (Header[12] shl 16) or (Header[13] shl 24);
        OffBits := 14 + 40;
      end else begin
        bpp    := Header[28] or (Header[29] shl 8);
        Compression := 0;
        OffBits := 14 + 12;
        DataOffs := OffBits;
      end;
      if (bpp <> 24) and (bpp <> 8) then
        raise Exception.Create('ImgIo: only 24bpp/8bpp BMP supported, got ' + IntToStr(bpp));
      if Compression <> 0 then
        raise Exception.Create('ImgIo: compressed BMP not supported');
      // палитра для 8bpp
      if bpp = 8 then begin
        SetLength(Palette, 256*4);
        S.Position := OffBits;
        ReadExact(S, Palette[0], 256*4);
      end;
      RowSize := ((W*bpp + 31) div 32) * 4;
      ImageSize := RowSize*H;
      SetLength(Data, ImageSize);
      S.Position := DataOffs;
      ReadExact(S, Data[0], ImageSize);
      SetLength(Result, H);
      for y := 0 to H - 1 do
        SetLength(Result[y], W);
      PadBytes := RowSize - (W*bpp div 8);
      for y := 0 to H - 1 do begin
        idx := y*RowSize;
        for x := 0 to W - 1 do begin
          if bpp = 24 then begin
            B := Data[idx + x*3 + 0];
            G := Data[idx + x*3 + 1];
            R := Data[idx + x*3 + 2];
          end else begin
            i := Data[idx + x]*4;
            B := Palette[i + 0];
            G := Palette[i + 1];
            R := Palette[i + 2];
          end;
          if TopDown then
            Result[y, x] := GreyOf(R, G, B)
          else
            Result[H - 1 - y, x] := GreyOf(R, G, B);
        end;
      end;
    finally
      S.Free;
    end;
  end; // BmpLoadToArray();

  function ImageLoadToArray(FileName: TFileName): TImageArray;
  var Ext       : String;
      Img       : TFPMemoryImage;
      Reader    : TFPCustomImageReader;
      x, y      : LongInt;
      C         : TFPColor;
  begin
    Ext := LowerCase(ExtractFileExt(FileName));
    if (Ext = '.bmp') then begin
      Result := BmpLoadToArray(FileName);
      Exit;
    end;
    Img := TFPMemoryImage.Create(0, 0);
    try
      Reader := nil;
      if (Ext = '.jpg') or (Ext = '.jpeg') then Reader := TFPReaderJPEG.Create
      else if Ext = '.png' then Reader := TFPReaderPNG.Create
      else raise Exception.Create('ImgIo: unsupported image format: ' + FileName);
      try
        Img.LoadFromFile(FileName, Reader);
      finally
        Reader.Free;
      end;
      SetLength(Result, Img.Height);
      for y := 0 to Img.Height - 1 do begin
        SetLength(Result[y], Img.Width);
        for x := 0 to Img.Width - 1 do begin
          C := Img.Colors[x, y];
          Result[y, x] := RoundToByte(0.30*(C.Red/256) + 0.59*(C.Green/256) + 0.11*(C.Blue/256));
        end;
      end;
    finally
      Img.Free;
    end;
  end; // ImageLoadToArray();

  procedure ArrayToBmp(Arr: TImageArray; FileName: TFileName);
  var S      : TFileStream;
      H, W   : LongInt;
      RowSize, ImageSize, FileSize : LongInt;
      Buf    : TByteArr;
      y, x   : LongInt;
      byteRow: TByteArr;
      i, k   : LongInt;
  begin
    H := Length(Arr);
    if H = 0 then Exit;
    W := Length(Arr[0]);
    RowSize := ((W*24 + 31) div 32)*4;
    ImageSize := RowSize*H;
    FileSize := 14 + 40 + ImageSize;
    SetLength(Buf, FileSize);
    FillChar(Buf[0], FileSize, 0);
    Buf[0] := Ord('B'); Buf[1] := Ord('M');
    // размер файла
    k := FileSize;
    for i := 0 to 3 do begin Buf[2+i] := k and $FF; k := k shr 8; end;
    // смещение данных
    k := 54;
    for i := 0 to 3 do begin Buf[10+i] := k and $FF; k := k shr 8; end;
    // BITMAPINFOHEADER (40)
    Buf[14] := 40;
    k := W;
    for i := 0 to 3 do begin Buf[18+i] := k and $FF; k := k shr 8; end;
    k := H;
    for i := 0 to 3 do begin Buf[22+i] := k and $FF; k := k shr 8; end;
    Buf[26] := 1; // planes
    Buf[28] := 24; // bpp
    // данные снизу вверх
    SetLength(byteRow, RowSize);
    FillChar(byteRow[0], RowSize, 0);
    for y := 0 to H - 1 do begin
      FillChar(byteRow[0], RowSize, 0);
      for x := 0 to W - 1 do begin
        k := x*3;
        byteRow[k+0] := Arr[H-1-y, x];
        byteRow[k+1] := Arr[H-1-y, x];
        byteRow[k+2] := Arr[H-1-y, x];
      end;
      Move(byteRow[0], Buf[54 + y*RowSize], RowSize);
    end;
    S := TFileStream.Create(FileName, fmCreate);
    try
      S.Write(Buf[0], FileSize);
    finally
      S.Free;
    end;
  end; // ArrayToBmp();

  procedure ArrayToPgm(Arr: TImageArray; FileName: TFileName);
  var S   : TextFile;
      H, W, y, x: LongInt;
      Line: String;
  begin
    H := Length(Arr);
    if H = 0 then Exit;
    W := Length(Arr[0]);
    AssignFile(S, FileName);
    Rewrite(S);
    WriteLn(S, 'P2');
    WriteLn(S, W, ' ', H);
    WriteLn(S, '255');
    for y := 0 to H - 1 do begin
      Line := '';
      for x := 0 to W - 1 do begin
        Line := Line + IntToStr(Arr[y, x]) + ' ';
      end;
      WriteLn(S, Line);
    end;
    CloseFile(S);
  end; // ArrayToPgm();

end.
