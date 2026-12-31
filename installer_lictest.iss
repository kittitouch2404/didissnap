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

[Files]
Source: "pkg\Didis_LicenseTest\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Didis License Test"; Filename: "{app}\Didis_LicenseTest.exe"
; ถอนการติดตั้ง: เมนู Start → "Uninstall Didis License Test" (หรือ Settings → Apps → Didis License Test)
Name: "{autoprograms}\Uninstall Didis License Test"; Filename: "{uninstallexe}"
Name: "{autodesktop}\Didis License Test"; Filename: "{app}\Didis_LicenseTest.exe"; Tasks: desktopicon

[Run]
; shellexec: เครื่องที่ตั้ง "Run as administrator" ไว้ที่โปรแกรม → Windows ถามสิทธิ์แล้วเปิดให้ (แบบเดิมขึ้น CreateProcess failed; code 740)
Filename: "{app}\Didis_LicenseTest.exe"; Description: "{cm:LaunchProgram,Didis License Test}"; Flags: shellexec nowait postinstall skipifsilent

; ถอนการติดตั้ง: ไม่ลบไฟล์ที่โปรแกรมสร้างไว้ในโฟลเดอร์ — ตั้งใจเก็บไว้

[Messages]
; บอกลูกค้าตรง ๆ ว่าไฟล์ติดตั้งจะหายไป
FinishedLabelNoIcons=Setup has finished installing [name].%n%nThis setup file is deleted automatically.%nไฟล์ติดตั้งนี้จะถูกลบเองอัตโนมัติ
FinishedLabel=Setup has finished installing [name]. You can start it from the installed shortcuts.%n%nThis setup file is deleted automatically.%nไฟล์ติดตั้งนี้จะถูกลบเองอัตโนมัติ

[Code]
// ลบไฟล์ setup ตัวเองทุกครั้งที่ติดตั้งสำเร็จ (ไม่มีตัวเลือกให้ปิด)
//  ลบตัวเองตอนยังเปิดอยู่ไม่ได้ → ให้ cmd วนลองลบทุกวินาที (นานสุด ~30 นาที) เริ่มตั้งแต่ลงไฟล์เสร็จ
//  → ค้างหน้าสุดท้ายไว้ / ปิดด้วย Task Manager ก็ยังถูกลบ · ยกเลิก / ลงไม่สำเร็จ = ไม่ถึงตรงนี้ ไฟล์ยังอยู่
procedure CurStepChanged(CurStep: TSetupStep);
var
  R: Integer;
  F: String;
begin
  if CurStep = ssPostInstall then begin
    F := ExpandConstant('{srcexe}');
    Exec(ExpandConstant('{cmd}'), '/D /C for /L %i in (1,1,1800) do @if exist "' + F + '" (ping -n 2 127.0.0.1 >nul & del /F /Q "' + F + '" 2>nul) else exit', ExpandConstant('{sys}'), SW_HIDE, ewNoWait, R);
  end;
end;
