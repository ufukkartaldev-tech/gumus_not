; =====================================================================
; GümüşNot - Inno Setup Kurulum Sihirbazı Betiği
; Sürüm: 1.0.2 (Masaüstü Windows)
; Geliştirici: Ufuk Kartal (ufuk.kartal.dev@gmail.com)
; =====================================================================

#define MyAppName "GümüşNot"
#define MyAppVersion "1.0.2"
#define MyAppPublisher "Ufuk Kartal"
#define MyAppContact "ufuk.kartal.dev@gmail.com"
#define MyAppExeName "connected_notebook.exe"
#define MyAppAssocName MyAppName + " Belgesi"
#define MyAppAssocExt ".md"
#define MyAppAssocKey StringChange(MyAppAssocName, " ", "") + MyAppAssocExt

[Setup]
; Temel Uygulama Bilgileri
AppId={{C8E19F52-0B8E-4A42-9D45-7E3B1C5D8A90}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL=mailto:{#MyAppContact}
AppSupportURL=mailto:{#MyAppContact}
AppUpdatesURL=mailto:{#MyAppContact}

; Kurulum Dizin Ayarları (UAC / Yönetici İzin Problemlerini Önleyen Modern Kullanıcı Modu)
; lowest: Kullanıcı izni gerektirmez, %LocalAppData%\Programs içine kurar. Böylece Program Files kilitlenmelerinden kaçınır.
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
DefaultDirName={localappdata}\Programs\GumusNot
DisableProgramGroupPage=yes
DefaultGroupName={#MyAppName}

; YASAL SÖZLEŞME VE LİSANS ENTEGRASYONU (Zorunlu Onay Kutucuğu)
LicenseFile=..\SOZLESME.txt
InfoBeforeFile=..\GIZLILIK.txt

; Çıktı Dosyası ve Sıkıştırma Ayarları
OutputDir=..\build\installer
OutputBaseFilename=GumusNot_Setup_v{#MyAppVersion}
SetupIconFile=..\windows\runner\resources\app_icon.ico
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern

[Languages]
Name: "turkish"; MessagesFile: "compiler:Languages\Turkish.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
; Derlenmiş Taşınabilir İkili Dosyalar ve Eklentiler
Source: "..\GumusNot_Windows_1.0\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

; Yasal Metinler ve Belgeler
Source: "..\SOZLESME.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\GIZLILIK.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\LISANSLAR.txt"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; IconFilename: "{app}\{#MyAppExeName}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon; IconFilename: "{app}\{#MyAppExeName}"

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,{#StringChange(MyAppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent
