{*******************************************************}
{                                                       }
{      Image Library for Bachelor Diploma Project       }
{               MSTU n.a. Bauman, ICS-1                 }
{              GNU GPL 2009, Simkin A.V.                }
{                                                       }
{*******************************************************}
{   Portable glyph templates (FPC port, 2026)           }
{   Восстановлена генерация из шрифта RoadNumbers       }
{   (TTF пре-рендер 72pt, см. ImgGlyphsFontData.inc).   }
{   Fallback на битовый шрифт для символов вне набора.  }
{*******************************************************}
unit ImgGlyphs;
 { Модуль отрисовки шаблонов символов без VCL }

interface

  uses
  ImgLibTypes;

  type
    TFontStyle = (fsBold, fsItalic, fsUnderline, fsStrikeOut);
    TFontStyles = set of TFontStyle;

  const
    cGlyphRows = 7;
    cGlyphCols = 5;

  type
    TGlyphRows = array[0..cGlyphRows - 1] of ShortString;

  // Рендерит глиф в грубую матрицу пикселей (градации серого),
  // эквивалент iCreateBMPwithFontSymbol + iBMPtoArray.
  // Параметры Size/FName/FStyles сохранены для совместимости сигнатуры.
  function GlyphSymbolToArray(Symbol: Char; Size: Integer; FName: String; FStyles: TFontStyles): TImageArray;

  // Возвращает матрицу глифа (cRows строк по cCols символов '0'/'1')
  function GlyphRows(Symbol: Char): TGlyphRows;

implementation

  {$include 'ImgGlyphsFontData.inc'}

  function FindFontGlyphIndex(Symbol: Char): Integer;
  var i: Integer;
  begin
    Result := -1;
    for i := 0 to cFontGlyphCount - 1 do
      if cFontGlyphs[i].Symbol = Symbol then begin
        Result := i;
        Exit;
      end;
  end; // FindFontGlyphIndex();

  const
    cCellPx = 8; // размер "пикселя" матрицы глифа

  type
    TGlyphDef = record
      Symbol: Char;
      R: array[0..cGlyphRows - 1] of ShortString;
    end;

  const
    cGlyphDefs: array[0..23] of TGlyphDef = (
      (Symbol: '0'; R: ('01110', '10001', '10001', '10001', '10001', '10001', '01110')),
      (Symbol: '1'; R: ('00100', '01100', '00100', '00100', '00100', '00100', '01110')),
      (Symbol: '2'; R: ('01110', '10001', '00001', '00010', '00100', '01000', '11111')),
      (Symbol: '3'; R: ('11111', '00010', '00100', '00010', '00001', '10001', '01110')),
      (Symbol: '4'; R: ('00010', '00110', '01010', '10010', '11111', '00010', '00010')),
      (Symbol: '5'; R: ('11111', '10000', '11110', '00001', '00001', '10001', '01110')),
      (Symbol: '6'; R: ('00110', '01000', '10000', '11110', '10001', '10001', '01110')),
      (Symbol: '7'; R: ('11111', '00001', '00010', '00100', '01000', '01000', '01000')),
      (Symbol: '8'; R: ('01110', '10001', '10001', '01110', '10001', '10001', '01110')),
      (Symbol: '9'; R: ('01110', '10001', '10001', '01111', '00001', '00010', '01100')),
      (Symbol: 'A'; R: ('01110', '10001', '10001', '11111', '10001', '10001', '10001')),
      (Symbol: 'B'; R: ('11110', '10001', '10001', '11110', '10001', '10001', '11110')),
      (Symbol: 'C'; R: ('01110', '10001', '10000', '10000', '10000', '10001', '01110')),
      (Symbol: 'E'; R: ('11111', '10000', '10000', '11110', '10000', '10000', '11111')),
      (Symbol: 'H'; R: ('10001', '10001', '10001', '11111', '10001', '10001', '10001')),
      (Symbol: 'K'; R: ('10001', '10010', '10100', '11000', '10100', '10010', '10001')),
      (Symbol: 'M'; R: ('10001', '11011', '10101', '10101', '10001', '10001', '10001')),
      (Symbol: 'O'; R: ('01110', '10001', '10001', '10001', '10001', '10001', '01110')),
      (Symbol: 'P'; R: ('11110', '10001', '10001', '11110', '10000', '10000', '10000')),
      (Symbol: 'T'; R: ('11111', '00100', '00100', '00100', '00100', '00100', '00100')),
      (Symbol: 'X'; R: ('10001', '10001', '01010', '00100', '01010', '10001', '10001')),
      (Symbol: 'Y'; R: ('10001', '10001', '01010', '00100', '00100', '00100', '00100')),
      (Symbol: ' '; R: ('00000', '00000', '00000', '00000', '00000', '00000', '00000')),
      (Symbol: '?'; R: ('01110', '10001', '00001', '00010', '00100', '00000', '00100'))
      );

  function FindGlyphIndex(Symbol: Char): Integer;
  var i: Integer;
  begin
    Result := -1;
    for i := 0 to High(cGlyphDefs) do
      if cGlyphDefs[i].Symbol = Symbol then begin
        Result := i;
        Exit;
      end;
  end; // FindGlyphIndex();

  function GlyphRows(Symbol: Char): TGlyphRows;
  var idx, r: Integer;
  begin
    idx := FindGlyphIndex(Symbol);
    if idx < 0 then idx := FindGlyphIndex('?');
    for r := 0 to cGlyphRows - 1 do
      Result[r] := cGlyphDefs[idx].R[r];
  end; // GlyphRows();

  function GlyphSymbolToArray(Symbol: Char; Size: Integer; FName: String; FStyles: TFontStyles): TImageArray;
  var idx, r, c, x, y, i, j: Integer;
  begin
    idx := FindFontGlyphIndex(Symbol);
    if idx >= 0 then begin
      with cFontGlyphs[idx] do begin
        SetLength(Result, H);
        for i := 0 to H - 1 do begin
          SetLength(Result[i], W);
          for j := 0 to W - 1 do
            Result[i, j] := Data[i*W + j];
        end;
      end;
      Exit;
    end;
    idx := FindGlyphIndex(Symbol);
    if idx < 0 then idx := FindGlyphIndex('?');
    SetLength(Result, cGlyphRows*cCellPx);
    for i := 0 to High(Result) do
      SetLength(Result[i], cGlyphCols*cCellPx);
    for i := 0 to High(Result) do
      for j := 0 to High(Result[i]) do
        Result[i, j] := 255;
    for r := 0 to cGlyphRows - 1 do
      for c := 0 to cGlyphCols - 1 do
        if (cGlyphDefs[idx].R[r][c + 1] = '1') then
          for y := 0 to cCellPx - 1 do
            for x := 0 to cCellPx - 1 do
              Result[r*cCellPx + y, c*cCellPx + x] := 0;
    // параметры сохранены для совместимости сигнатуры
    if (Size = 0) or (FName = '') or (FStyles = []) then ;
  end; // GlyphSymbolToArray();

end.
