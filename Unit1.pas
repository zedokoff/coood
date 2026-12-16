unit Unit1;

interface

uses
  Windows, Messages, SysUtils, Variants, Classes, Graphics, Controls, Forms,
  Dialogs, StdCtrls;

type
  TForm1 = class(TForm)
    Button1: TButton;
    procedure Button1Click(Sender: TObject);
  private
    { Private declarations }
  public
    { Public declarations }
  end;

var
  Form1: TForm1;

implementation

{$R *.dfm}

uses ExportUnit;
procedure TForm1.Button1Click(Sender: TObject);
var
  Dir: string;
begin
  Dir := ExtractFilePath(Application.ExeName);
  ExportMdbToSql(
    Dir + 'Учет и контроль земельных участков.mdb',  // файл .mdb рядом с .exe
    Dir + 'zemli.sql',                               // результат
    'zemli');                                        // имя базы в MySQL
  ShowMessage('Готово: ' + Dir + 'zemli.sql');
end;

end.
