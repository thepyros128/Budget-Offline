; Installateur de la version PC hors ligne (Inno Setup).
; Même code que la version synchronisée, fabriqué avec --dart-define=OFFLINE=true.
; Remplace l'ancien logiciel PC hors ligne (Python) : même dossier, même nom de programme
; (NihoulTaktziv.exe) ; ses données sont reprises au premier lancement, sans être effacées.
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
; restes de l'ancien logiciel Python (le programme lui-même est remplacé)
Type: filesandordirs; Name: "{app}\_internal"
Type: files; Name: "{app}\build_info.json"
; anciens raccourcis (remplacés par ceux de cette installation)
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
// Dossier de l'ancien logiciel (retenu dans le registre par son installateur), sinon le dossier habituel.
function OldDir(Param: String): String;
var
  Dir: String;
begin
  if RegQueryStringValue(HKCU, 'Software\NihoulTaktziv', 'InstallDir', Dir) and (Dir <> '') then
    Result := Dir
  else
    Result := ExpandConstant('{autopf32}\NihoulTaktziv');
end;
