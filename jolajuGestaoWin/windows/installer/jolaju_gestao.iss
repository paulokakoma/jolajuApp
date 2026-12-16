; Instalador da Jolaju Gestão (Windows), gerado pela GitHub Actions a cada
; etiqueta gestao-win-vX.Y.Z (ver .github/workflows/windows-installer.yml).
;
; Compilar à mão (no Windows, depois de flutter build windows --release):
;   ISCC.exe /DAppVersion=1.0.1 windows\installer\jolaju_gestao.iss
;
; Instala por utilizador (sem pedir administrador). A base local e a sessão
; ficam em %APPDATA%\com.jolaju (o CompanyName do Runner.rc: não mudar, ou
; a app deixa de encontrar os dados), fora da pasta do programa: atualizar ou desinstalar não
; apaga os dados.

#ifndef AppVersion
  #define AppVersion "1.0.0"
#endif

#define AppName "Jolaju Gestão"
#define AppExe "jolaju_gestao_win.exe"
#define BuildDir "..\..\build\windows\x64\runner\Release"

[Setup]
; Id fixo: é o que faz cada versão nova atualizar a anterior.
AppId={{3BD63F4E-E1A5-4BC0-A4B5-0E388DA889E7}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher=Jolaju
VersionInfoVersion={#AppVersion}
DefaultDirName={localappdata}\Programs\Jolaju Gestao
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
DisableDirPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#AppExe}
UninstallDisplayName={#AppName}
OutputDir=..\..\build\installer
OutputBaseFilename=JolajuGestao-Setup-{#AppVersion}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes
; Assinatura (certificado autoassinado da Jolaju): o workflow define a
; ferramenta "jolaju" com ISCC /Sjolaju=... e /DSign. Assina o instalador e o
; desinstalador.
#ifdef Sign
SignTool=jolaju
SignedUninstaller=yes
#endif
RestartApplications=no

[Languages]
Name: "pt"; MessagesFile: "compiler:Languages\Portuguese.isl"

[Tasks]
Name: "desktopicon"; Description: "Criar atalho no Ambiente de Trabalho"; GroupDescription: "Atalhos:"

[Files]
Source: "{#BuildDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\{#AppExe}"
Name: "{group}\Desinstalar {#AppName}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExe}"; Description: "Abrir a {#AppName}"; Flags: nowait postinstall skipifsilent
