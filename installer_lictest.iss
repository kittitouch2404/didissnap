; ตัวติดตั้งตัวทดสอบระบบล็อกอิน (HWID) — CI สร้างให้ (.github/workflows/build-lictest.yml)
; แยก AppId / โฟลเดอร์ / ทางลัดจากโปรแกรมจริง → ลงคู่กันได้ ไม่ทับกัน
; ติดตั้งแบบผู้ใช้คนเดียว (ไม่ต้องสิทธิ์ admin) ที่ %LOCALAPPDATA%\Programs\Didis_LicenseTest
#ifndef MyVer
  #define MyVer "1.0.0"
#endif

[Setup]
AppId={{C61F0A3D-92B7-4E58-A4D0-7B3E58C1F926}
AppName=Didis License Test
AppVersion={#MyVer}
AppVerName=Didis License Test {#MyVer}
AppPublisher=OYT
DefaultDirName={localappdata}\Programs\Didis_LicenseTest
DefaultGroupName=Didis License Test
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
OutputDir=.
OutputBaseFilename=Didis_LicenseTest_Setup
SetupIconFile=assets\icon\didissnap.ico
UninstallDisplayIcon={app}\Didis_LicenseTest.exe
UninstallDisplayName=Didis License Test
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
Name: "delsetup"; Description: "Delete this setup file after installing / ลบไฟล์ติดตั้งนี้หลังติดตั้งเสร็จ"; GroupDescription: "Setup file:"

[Files]
Source: "pkg\Didis_LicenseTest\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Didis License Test"; Filename: "{app}\Didis_LicenseTest.exe"
; ถอนการติดตั้ง: เมนู Start → "Uninstall Didis License Test" (หรือ Settings → Apps → Didis License Test)
Name: "{autoprograms}\Uninstall Didis License Test"; Filename: "{uninstallexe}"
Name: "{autodesktop}\Didis License Test"; Filename: "{app}\Didis_LicenseTest.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\Didis_LicenseTest.exe"; Description: "{cm:LaunchProgram,Didis License Test}"; Flags: nowait postinstall skipifsilent

; ถอนการติดตั้ง: ไม่ลบไฟล์ที่โปรแกรมสร้างไว้ในโฟลเดอร์ — ตั้งใจเก็บไว้

[Code]
// ลบไฟล์ setup ตัวเองหลังติดตั้งสำเร็จ (ติ๊กออกได้) · ตัว setup ลบตัวเองตอนยังเปิดอยู่ไม่ได้ → ให้ cmd รอปิดแล้วลบ ลองซ้ำ ~20 วิ
//  ยกเลิก / ติดตั้งไม่สำเร็จ = ไม่ถึง ssDone → ไฟล์ยังอยู่
procedure CurStepChanged(CurStep: TSetupStep);
var
  R: Integer;
  F: String;
begin
  if (CurStep = ssDone) and WizardIsTaskSelected('delsetup') then begin
    F := ExpandConstant('{srcexe}');
    Exec(ExpandConstant('{cmd}'), '/D /C for /L %i in (1,1,20) do @if exist "' + F + '" (ping -n 2 127.0.0.1 >nul & del /F /Q "' + F + '")', ExpandConstant('{sys}'), SW_HIDE, ewNoWait, R);
  end;
end;
