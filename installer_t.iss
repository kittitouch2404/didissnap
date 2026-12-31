; ตัวติดตั้ง Didislivelog_T (รถ Toyota) บน Windows (Inno Setup) — CI สร้างให้ (.github/workflows/build-windows-t.yml)
; ติดตั้งแบบผู้ใช้คนเดียว (ไม่ต้องสิทธิ์ admin) ที่ %LOCALAPPDATA%\Programs\Didislivelog_T
;  → โปรแกรมอัปเดตตัวเอง (คัดลอกทับโฟลเดอร์) ได้โดยไม่ติดสิทธิ์ Program Files
#ifndef MyVer
  #define MyVer "1.0.0"
#endif

[Setup]
AppId={{4B9D7E12-6A3C-4C58-8F21-3D6E9A1B7C44}
AppName=Didislivelog_T
AppVersion={#MyVer}
AppVerName=Didislivelog_T {#MyVer}
AppPublisher=OYT
DefaultDirName={localappdata}\Programs\Didislivelog_T
DefaultGroupName=Didislivelog_T
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
OutputDir=.
OutputBaseFilename=Didislivelog_T_Setup
SetupIconFile=assets\icon\didislivelog_t.ico
UninstallDisplayIcon={app}\Didislivelog_T.exe
UninstallDisplayName=Didislivelog_T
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
Source: "pkg\Didislivelog_T\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Didislivelog_T"; Filename: "{app}\Didislivelog_T.exe"
; ถอนการติดตั้ง: เมนู Start → "Uninstall Didislivelog_T" (หรือ Settings → Apps → Didislivelog_T)
Name: "{autoprograms}\Uninstall Didislivelog_T"; Filename: "{uninstallexe}"
Name: "{autodesktop}\Didislivelog_T"; Filename: "{app}\Didislivelog_T.exe"; Tasks: desktopicon

[Run]
; shellexec: เครื่องที่ตั้ง "Run as administrator" ไว้ที่โปรแกรม → Windows ถามสิทธิ์แล้วเปิดให้ (แบบเดิมขึ้น CreateProcess failed; code 740)
Filename: "{app}\Didislivelog_T.exe"; Description: "{cm:LaunchProgram,Didislivelog_T}"; Flags: shellexec nowait postinstall skipifsilent
; อัปเดตจากในโปรแกรม (ติดตั้งแบบเงียบ) → เปิดโปรแกรมตัวใหม่ให้เอง
Filename: "{app}\Didislivelog_T.exe"; Flags: shellexec nowait skipifnotsilent

; ถอนการติดตั้ง: ไม่ลบไฟล์ที่โปรแกรมสร้างไว้ในโฟลเดอร์ (เช่น didissnap_master.key ของเครื่องเจ้าของ · j2534log.ini) — ตั้งใจเก็บไว้
