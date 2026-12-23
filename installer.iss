; ตัวติดตั้ง Didissnap บน Windows (Inno Setup) — CI สร้างให้ (.github/workflows/build-windows.yml)
; ติดตั้งแบบผู้ใช้คนเดียว (ไม่ต้องสิทธิ์ admin) ที่ %LOCALAPPDATA%\Programs\Didissnap
;  → โปรแกรมอัปเดตตัวเอง (คัดลอกทับโฟลเดอร์) ได้โดยไม่ติดสิทธิ์ Program Files
#ifndef MyVer
  #define MyVer "1.0.0"
#endif

[Setup]
AppId={{8E4C2B71-5D3A-4F0E-9B6C-2A7D1E5F3C90}
AppName=Didissnap
AppVersion={#MyVer}
AppVerName=Didissnap {#MyVer}
AppPublisher=OYT
DefaultDirName={localappdata}\Programs\Didissnap
DefaultGroupName=Didissnap
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
OutputDir=.
OutputBaseFilename=Didissnap_Setup
SetupIconFile=assets\icon\didissnap.ico
UninstallDisplayIcon={app}\Didissnap.exe
UninstallDisplayName=Didissnap
Compression=lzma2
SolidCompression=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
CloseApplications=yes
WizardStyle=modern

[Languages]
Name: "en"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "pkg\Didissnap\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Didissnap"; Filename: "{app}\Didissnap.exe"
; ถอนการติดตั้ง: เมนู Start → "Uninstall Didissnap" (หรือ Settings → Apps → Didissnap)
Name: "{autoprograms}\Uninstall Didissnap"; Filename: "{uninstallexe}"
Name: "{autodesktop}\Didissnap"; Filename: "{app}\Didissnap.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\Didissnap.exe"; Description: "{cm:LaunchProgram,Didissnap}"; Flags: nowait postinstall skipifsilent
; อัปเดตจากในโปรแกรม (ติดตั้งแบบเงียบ) → เปิดโปรแกรมตัวใหม่ให้เอง
Filename: "{app}\Didissnap.exe"; Flags: nowait skipifnotsilent

; ถอนการติดตั้ง: ไม่ลบไฟล์ที่โปรแกรมสร้างไว้ในโฟลเดอร์ (เช่น didissnap_master.key ของเครื่องเจ้าของ · j2534log.ini) — ตั้งใจเก็บไว้
