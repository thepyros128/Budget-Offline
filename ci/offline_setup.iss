; Installer for the offline PC version (Inno Setup).
; Same code as the synced version, built with --dart-define=OFFLINE=true.
; Replaces the old offline PC software (Python): same folder, same program name
; (NihoulTaktziv.exe); its data is imported on first launch, without being erased.
#define AppVer GetEnv("APP_VERSION")
#define AppTitle "ניהול תקציב"
#define Exe "NihoulTaktziv.exe"

[Setup]
AppId={{3B7F1C64-9D2E-4A58-B0C3-7E41A9D5F218}
AppName={#AppTitle}
AppVersion={#AppVer}
AppVerName={#AppTitle} {#AppVer}
AppPublisher=Nihoul Taktziv
DefaultDirName={code:OldDir}
DisableProgramGroupPage=yes
PrivilegesRequired=admin
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
OutputDir=..\ci-out
OutputBaseFilename=NihoulTaktziv-Offline-Setup
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#Exe}
UninstallDisplayName={#AppTitle}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes

[Languages]
Name: "he"; MessagesFile: "compiler:Languages\Hebrew.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[InstallDelete]
; leftovers of the old Python software (the program itself is replaced)
Type: filesandordirs; Name: "{app}\_internal"
Type: files; Name: "{app}\build_info.json"
; old shortcuts (replaced by those of this installation)
Type: files; Name: "{userdesktop}\{#AppTitle}.lnk"
Type: files; Name: "{userprograms}\{#AppTitle}.lnk"

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\{#AppTitle}"; Filename: "{app}\{#Exe}"
Name: "{autodesktop}\{#AppTitle}"; Filename: "{app}\{#Exe}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#Exe}"; Description: "{cm:LaunchProgram,{#AppTitle}}"; Flags: nowait postinstall skipifsilent

[Code]
// Folder of the old software (stored in the registry by its installer), otherwise the usual folder.
function OldDir(Param: String): String;
var
  Dir: String;
begin
  if RegQueryStringValue(HKCU, 'Software\NihoulTaktziv', 'InstallDir', Dir) and (Dir <> '') then
    Result := Dir
  else
    Result := ExpandConstant('{autopf32}\NihoulTaktziv');
end;
