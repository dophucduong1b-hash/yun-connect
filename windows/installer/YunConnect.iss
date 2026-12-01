; Script Inno Setup 6 tạo bộ cài đặt YunConnect-Setup-<version>.exe cho Windows.

#ifndef MyAppVersion
  #define MyAppVersion "2.0.0"
#endif

[Setup]
AppId={{8E9F4E2D-5F1A-4D2B-9E3A-1C4A8B7D6E21}
AppName=YunConnect
AppVersion={#MyAppVersion}
AppPublisher=YunConnect
DefaultDirName={autopf}\YunConnect
DefaultGroupName=YunConnect
AllowNoIcons=yes
OutputDir=..\..\dist
OutputBaseFilename=YunConnect-Setup-{#MyAppVersion}
SetupIconFile=..\runner\resources\app_icon.ico
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=admin

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\YunConnect"; Filename: "{app}\YunConnect.exe"
Name: "{autodesktop}\YunConnect"; Filename: "{app}\YunConnect.exe"; Tasks: desktopicon

[Run]
; Mở rule tường lửa cho mạng Private để thiết bị khác trong LAN thấy được máy này
Filename: "netsh"; Parameters: "advfirewall firewall add rule name=""YunConnect"" dir=in action=allow program=""{app}\YunConnect.exe"" profile=private"; Flags: runhidden waituntilterminated
Filename: "{app}\YunConnect.exe"; Description: "{cm:LaunchProgram,YunConnect}"; Flags: nowait postinstall skipifsilent

[UninstallRun]
Filename: "netsh"; Parameters: "advfirewall firewall delete rule name=""YunConnect"" program=""{app}\YunConnect.exe"""; Flags: runhidden waituntilterminated; RunOnceId: "RemoveYunConnectFirewall"
