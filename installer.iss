[Setup]
AppName=Smart Book Library
AppVersion=1.1.0
DefaultDirName={userpf}\SmartBookLibrary
DefaultGroupName=Smart Book Library
OutputDir=output
OutputBaseFilename=SmartBookLibrary-Setup
Compression=lzma
SolidCompression=yes
PrivilegesRequired=lowest
ArchitecturesInstallIn64BitMode=x64

[Files]
Source: "build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{group}\Smart Book Library"; Filename: "{app}\smart_book_library.exe"
Name: "{autodesktop}\Smart Book Library"; Filename: "{app}\smart_book_library.exe"

[Run]
Filename: "{app}\smart_book_library.exe"; Description: "Smart Book Library"; Flags: nowait postinstall skipifsilent
