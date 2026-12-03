; Inno Setup script for the Windows installer (§35).
; Built by .github/workflows/build.yml:  iscc /DAppVersion=1.0.0 tools\windows\installer.iss
#ifndef AppVersion
  #define AppVersion "1.0.0"
#endif

[Setup]
AppId={{5B0C1A6E-9C1E-4B8F-9E5D-6E1A2C3B4D5F}
AppName=Nihon Tetsudo (日本鉄道)
AppVersion={#AppVersion}
AppPublisher=Nihon Tetsudo contributors
DefaultDirName={autopf}\NihonTetsudo
DefaultGroupName=Nihon Tetsudo
OutputDir=..\..\dist
OutputBaseFilename=NihonTetsudo-{#AppVersion}-windows-setup
SetupIconFile=..\..\app\windows\runner\resources\app_icon.ico
Compression=lzma2
SolidCompression=yes
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequiredOverridesAllowed=dialog

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "japanese"; MessagesFile: "compiler:Languages\Japanese.isl"

[Files]
Source: "..\..\app\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{group}\Nihon Tetsudo 日本鉄道"; Filename: "{app}\nihon_tetsudo.exe"
Name: "{autodesktop}\Nihon Tetsudo 日本鉄道"; Filename: "{app}\nihon_tetsudo.exe"; Tasks: desktopicon

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Run]
Filename: "{app}\nihon_tetsudo.exe"; Description: "{cm:LaunchProgram,Nihon Tetsudo}"; Flags: nowait postinstall skipifsilent
