unit ExportUnit;

interface

procedure ExportMdbToSql(const MdbFile, SqlFile, DbName: string);

implementation

uses
  System.SysUtils, System.Classes, System.StrUtils, Data.DB, Data.Win.ADODB;

// имя таблицы/поля в обратных кавычках MySQL
function Q(const S: string): string;
begin
  Result := '`' + StringReplace(S, '`', '``', [rfReplaceAll]) + '`';
end;

// строковый литерал MySQL
function SqlStr(const S: string): string;
begin
  Result := '''' + StringReplace(StringReplace(S, '\', '\\', [rfReplaceAll]),
    '''', '''''', [rfReplaceAll]) + '''';
end;

// первое поле вида Id_... (счётчик Access) станет первичным ключом AUTO_INCREMENT
function IsKeyField(D: TFieldDef; Index: Integer): Boolean;
begin
  Result := (D.DataType = ftAutoInc) or
    ((Index = 0) and (D.DataType in [ftInteger, ftSmallint]) and
     StartsText('Id', D.Name));
end;

function ColType(D: TFieldDef): string;
begin
  case D.DataType of
    ftSmallint, ftInteger, ftWord, ftAutoInc: Result := 'INT';
    ftLargeint: Result := 'BIGINT';
    ftFloat: Result := 'DOUBLE';
    ftBCD, ftFMTBcd, ftCurrency: Result := 'DECIMAL(19,4)';
    ftBoolean: Result := 'TINYINT(1)';
    ftDate: Result := 'DATE';
    ftTime: Result := 'TIME';
    ftDateTime, ftTimeStamp: Result := 'DATETIME';
    ftMemo, ftWideMemo, ftFmtMemo: Result := 'TEXT';
    ftString, ftWideString, ftFixedChar, ftFixedWideChar:
      if (D.Size > 0) and (D.Size <= 1000) then
        Result := 'VARCHAR(' + IntToStr(D.Size) + ')'
      else
        Result := 'TEXT';
    ftBlob, ftGraphic, ftBytes, ftVarBytes: Result := 'LONGBLOB';
  else
    Result := 'TEXT';
  end;
end;

function SqlValue(F: TField; const FS: TFormatSettings): string;
begin
  if F.IsNull then
    Exit('NULL');
  case F.DataType of
    ftSmallint, ftInteger, ftWord, ftAutoInc, ftLargeint:
      Result := F.AsString;
    ftFloat, ftBCD, ftFMTBcd, ftCurrency:
      Result := FloatToStr(F.AsFloat, FS);
    ftBoolean:
      if F.AsBoolean then Result := '1' else Result := '0';
    ftDate, ftTime, ftDateTime, ftTimeStamp:
      Result := '''' + FormatDateTime('yyyy-mm-dd hh:nn:ss', F.AsDateTime, FS) + '''';
    ftBlob, ftGraphic, ftBytes, ftVarBytes:
      Result := 'NULL';   // вложения/картинки этим способом не переносим
  else
    Result := SqlStr(F.AsString);
  end;
end;

procedure ExportMdbToSql(const MdbFile, SqlFile, DbName: string);
var
  Conn: TADOConnection;
  Qry: TADOQuery;
  Names: TStringList;
  W: TStreamWriter;
  Enc: TUTF8Encoding;
  FS: TFormatSettings;
  T, I: Integer;
  Cols, ColList, Vals, PK, TypeStr: string;
  D: TFieldDef;
begin
  FS := TFormatSettings.Create('en-US');
  Conn := TADOConnection.Create(nil);
  Qry := TADOQuery.Create(nil);
  Names := TStringList.Create;
  Enc := TUTF8Encoding.Create(False);          // UTF-8 без BOM
  W := TStreamWriter.Create(SqlFile, False, Enc);
  try
    Conn.LoginPrompt := False;
    Conn.ConnectionString :=
      'Provider=Microsoft.Jet.OLEDB.4.0;Data Source=' + MdbFile +
      ';Persist Security Info=False';
    Conn.Connected := True;
    Qry.Connection := Conn;
    Conn.GetTableNames(Names, False);          // без системных таблиц

    W.WriteLine('SET NAMES utf8mb4;');
    W.WriteLine('SET FOREIGN_KEY_CHECKS=0;');
    W.WriteLine('CREATE DATABASE IF NOT EXISTS ' + Q(DbName) +
      ' CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;');
    W.WriteLine('USE ' + Q(DbName) + ';');
    W.WriteLine('');

    for T := 0 to Names.Count - 1 do
    begin
      Qry.Close;
      Qry.SQL.Text := 'SELECT * FROM [' + Names[T] + ']';
      Qry.Open;

      Cols := '';
      ColList := '';
      PK := '';
      for I := 0 to Qry.FieldDefs.Count - 1 do
      begin
        D := Qry.FieldDefs[I];
        if IsKeyField(D, I) and (PK = '') then
        begin
          PK := D.Name;
          TypeStr := 'INT NOT NULL AUTO_INCREMENT';
        end
        else
          TypeStr := ColType(D);
        if I > 0 then
        begin
          Cols := Cols + ',' + sLineBreak;
          ColList := ColList + ', ';
        end;
        Cols := Cols + '  ' + Q(D.Name) + ' ' + TypeStr;
        ColList := ColList + Q(D.Name);
      end;
      if PK <> '' then
        Cols := Cols + ',' + sLineBreak + '  PRIMARY KEY (' + Q(PK) + ')';

      W.WriteLine('DROP TABLE IF EXISTS ' + Q(Names[T]) + ';');
      W.WriteLine('CREATE TABLE ' + Q(Names[T]) + ' (' + sLineBreak + Cols +
        sLineBreak + ') ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;');

      while not Qry.Eof do
      begin
        Vals := '';
        for I := 0 to Qry.FieldCount - 1 do
        begin
          if I > 0 then Vals := Vals + ', ';
          Vals := Vals + SqlValue(Qry.Fields[I], FS);
        end;
        W.WriteLine('INSERT INTO ' + Q(Names[T]) + ' (' + ColList +
          ') VALUES (' + Vals + ');');
        Qry.Next;
      end;
      W.WriteLine('');
    end;
    W.WriteLine('SET FOREIGN_KEY_CHECKS=1;');
  finally
    W.Free;
    Enc.Free;
    Names.Free;
    Qry.Free;
    Conn.Free;
  end;
end;

end.
