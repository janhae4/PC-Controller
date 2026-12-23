#ifndef MyAppVersion
  #define MyAppVersion "2.0.0"
#endif

#define MyAppName "PC Controller"
#define MyAppPublisher "PC Controller"
#define MyAppExeName "PCController.exe"
#define MyAgentExeName "PCController.Agent.exe"

[Setup]
AppId={{8D6B4F2C-9E3A-4C1B-B6F1-7A2E91C5D042}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
DefaultDirName={localappdata}\Programs\{#MyAppName}
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
OutputDir=..\release
OutputBaseFilename=PC-Controller-Setup-{#MyAppVersion}
SetupIconFile=..\Assets\icon.ico
UninstallDisplayIcon={app}\bin\{#MyAppExeName}
UninstallDisplayName={#MyAppName}
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
CloseApplications=yes
RestartApplications=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"
Name: "startup"; Description: "Start PC Controller automatically when Windows starts"; GroupDescription: "Startup:"

[InstallDelete]
; Clean up legacy pre-bin flat install layout when upgrading in place
Type: files; Name: "{app}\*.dll"; Check: IsLegacyFlatInstall
Type: files; Name: "{app}\*.winmd"; Check: IsLegacyFlatInstall
Type: files; Name: "{app}\*.pri"; Check: IsLegacyFlatInstall
Type: files; Name: "{app}\PCController.*"; Check: IsLegacyFlatInstall
Type: files; Name: "{app}\RestartAgent.exe"; Check: IsLegacyFlatInstall
Type: files; Name: "{app}\createdump.exe"; Check: IsLegacyFlatInstall
Type: files; Name: "{app}\WindowsAppRuntime.png"; Check: IsLegacyFlatInstall
Type: filesandordirs; Name: "{app}\Assets"; Check: IsLegacyFlatInstall
Type: filesandordirs; Name: "{app}\Microsoft.UI.Xaml"; Check: IsLegacyFlatInstall
Type: filesandordirs; Name: "{app}\runtimes"; Check: IsLegacyFlatInstall

[Files]
Source: "..\publish\app\*"; DestDir: "{app}\bin"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{app}\{#MyAppName}"; Filename: "{app}\bin\{#MyAppExeName}"; WorkingDir: "{app}\bin"; IconFilename: "{app}\bin\Assets\icon.ico"
Name: "{autoprograms}\{#MyAppName}"; Filename: "{app}\bin\{#MyAppExeName}"; WorkingDir: "{app}\bin"; IconFilename: "{app}\bin\Assets\icon.ico"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\bin\{#MyAppExeName}"; WorkingDir: "{app}\bin"; IconFilename: "{app}\bin\Assets\icon.ico"; Tasks: desktopicon

[Registry]
; Matches SettingsService.cs RunRegistryValueName ("PCControllerHost")
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "PCControllerHost"; ValueData: """{app}\bin\{#MyAgentExeName}"" --minimized"; Flags: uninsdeletevalue; Tasks: startup
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: none; ValueName: "PCControllerHost"; Flags: uninsdeletevalue

[Run]
Filename: "{app}\bin\{#MyAppExeName}"; WorkingDir: "{app}\bin"; Description: "{cm:LaunchProgram,{#StringChange(MyAppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent

[Code]
var
  HasLegacyFlatInstall: Boolean;

function IsLegacyFlatInstall(): Boolean;
begin
  Result := HasLegacyFlatInstall;
end;

procedure StopRunningProcesses();
var
  ResultCode: Integer;
begin
  Exec('taskkill.exe', '/F /IM {#MyAppExeName} /IM {#MyAgentExeName}', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  Sleep(400);
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  StopRunningProcesses();
  Result := '';
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  AppDir: String;
  FindRec: TFindRec;
begin
  if CurStep = ssInstall then
  begin
    AppDir := AddBackslash(ExpandConstant('{app}'));
    HasLegacyFlatInstall := FileExists(AppDir + '{#MyAppExeName}') and FileExists(AppDir + 'coreclr.dll');
    if HasLegacyFlatInstall and FindFirst(AppDir + '*', FindRec) then
    begin
      try
        repeat
          if (FindRec.Attributes and FILE_ATTRIBUTE_DIRECTORY <> 0) and
             (FindRec.Name <> '.') and (FindRec.Name <> '..') and (FindRec.Name <> 'bin') and
             FileExists(AppDir + FindRec.Name + '\Microsoft.ui.xaml.dll.mui') then
            DelTree(AppDir + FindRec.Name, True, True, True);
        until not FindNext(FindRec);
      finally
        FindClose(FindRec);
      end;
    end;
  end;
end;

function InitializeUninstall(): Boolean;
begin
  StopRunningProcesses();
  Result := True;
end;
