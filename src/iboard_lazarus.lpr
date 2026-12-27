{ iboard-lazarus: desktop client for an iboard blog. }
program iboard_lazarus;

{$mode objfpc}{$H+}

uses
  {$ifdef unix}cthreads,{$endif}
  Interfaces, SysUtils, Classes, Forms, BaseUnix,
  IbConfig, IbMain;

var
  Args: array of string;
  Env: TStringList;
  Cfg: TIbConfig;
  I: Integer;
  MainForm: TMainForm;
begin
  SetLength(Args, ParamCount);
  for I := 1 to ParamCount do
    Args[I - 1] := ParamStr(I);
  Env := ProcessEnvironment;
  try
    Cfg := LoadConfig(Args, Env);
  finally
    Env.Free;
  end;
  if Cfg.Help then
  begin
    WriteLn(Usage);
    Halt(0);
  end;
  if Cfg.Version then
  begin
    WriteLn('iboard-lazarus ', AppVersion);
    Halt(0);
  end;
  { a bad argument is a usage error; a missing URL or token is shown in the window }
  if Pos('unknown argument', Cfg.Error) > 0 then
  begin
    WriteLn(StdErr, 'iboard-lazarus: ', Cfg.Error);
    WriteLn(StdErr, Usage);
    Halt(2);
  end;
  RequireDerivedFormResource := False;
  Application.Title := 'iboard';
  Application.Scaled := True;
  Application.Initialize;
  StartConfig := Cfg;
  Application.CreateForm(TMainForm, MainForm);
  Application.Run;
  { Settings are saved as they change and the window has stopped its child
    processes once it is freed. Leave with _exit then: the fcitx5 input
    method plugin deletes a window from Qt's exit handlers after the LCL has
    torn Qt down, which crashes an otherwise clean quit. }
  MainForm.Free;
  Flush(Output);
  FpExit(0);
end.
