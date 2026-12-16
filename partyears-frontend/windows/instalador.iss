; Windows installer, built by the "windows" job of .github/workflows/paquetes.yml:
;   iscc /DVersion=1.0.0 windows\instalador.iss
; Per user (no administrator, no UAC): it goes to %LOCALAPPDATA%\Programs\PartyEars.

[Setup]
; Never change it: Windows uses it to know that a new installer updates the installed app.
AppId={{2A5ED10D-5B04-4C6D-9250-D95AA5099E5B}
AppName=PartyEars
AppVersion={#Version}
AppPublisher=Equipo PartyEars
DefaultDirName={autopf}\PartyEars
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..
OutputBaseFilename=PartyEars-windows-x64-instalador
SetupIconFile=runner\resources\app_icon.ico
UninstallDisplayIcon={app}\partyears_frontend.exe
WizardStyle=modern

[Languages]
Name: "es"; MessagesFile: "compiler:Languages\Spanish.isl"

[Tasks]
Name: "escritorio"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\PartyEars"; Filename: "{app}\partyears_frontend.exe"
Name: "{autodesktop}\PartyEars"; Filename: "{app}\partyears_frontend.exe"; Tasks: escritorio

[Run]
Filename: "{app}\partyears_frontend.exe"; Description: "{cm:LaunchProgram,PartyEars}"; Flags: nowait postinstall skipifsilent
