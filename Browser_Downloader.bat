@echo off
setlocal EnableExtensions
title Browser Downloader and Installer

:: ============================================================
:: VERIFICAR PRIVILEGIOS DE ADMINISTRADOR
:: ============================================================

powershell -NoProfile -Command ^
 "$p = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent()); if ($p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { exit 0 } else { exit 1 }"

if errorlevel 1 goto UACPrompt
goto gotAdmin

:UACPrompt
echo Solicitando privilegios de administrador...

set "vbsFile=%temp%\getadmin_%random%.vbs"

> "%vbsFile%" echo Set UAC = CreateObject^("Shell.Application"^)
>> "%vbsFile%" echo UAC.ShellExecute "cmd.exe", "/c """"%~f0""""", "", "runas", 1

cscript //nologo "%vbsFile%"
del "%vbsFile%" >nul 2>&1
exit /b

:gotAdmin
pushd "%~dp0"

:: ============================================================
:: CONFIGURACOES
:: ============================================================

set "downloadDir=%USERPROFILE%\Downloads"

if not exist "%downloadDir%" (
    mkdir "%downloadDir%"
)

:: ============================================================
:: DETECTAR ARQUITETURA DO WINDOWS
:: ============================================================

set "arch=32"

for /f "delims=" %%A in ('powershell -NoProfile -Command "if ([Environment]::Is64BitOperatingSystem) { '64' } else { '32' }"') do (
    set "arch=%%A"
)

echo.
echo ============================================
echo       BROWSER DOWNLOADER AND INSTALLER
echo ============================================
echo.
echo Arquitetura do Windows: %arch% bits
echo Pasta de download: %downloadDir%
echo.

:: ============================================================
:: MENU PRINCIPAL
:: ============================================================

:menu
echo.
echo ============================================
echo       SELECIONE UM NAVEGADOR
echo ============================================
echo.
echo [1] Microsoft Edge
echo [2] Brave
echo [3] Firefox
echo [4] Google Chrome (Enterprise Stable)
echo [5] Opera
echo [6] DuckDuckGo
echo [7] LibreWolf
echo [8] Slimjet
echo [9] Sair
echo.

set "choice="
set /p "choice=Digite sua escolha (1-9): "

if "%choice%"=="1" goto edge
if "%choice%"=="2" goto brave
if "%choice%"=="3" goto firefox
if "%choice%"=="4" goto chrome
if "%choice%"=="5" goto opera
if "%choice%"=="6" goto duckduckgo
if "%choice%"=="7" goto librewolf
if "%choice%"=="8" goto slimjet
if "%choice%"=="9" goto sair

echo.
echo Opcao invalida.
goto menu

:: ============================================================
:: MICROSOFT EDGE
:: ============================================================

:edge
set "browserName=Microsoft Edge"
set "fileName=MicrosoftEdgeSetup.exe"
set "url=https://go.microsoft.com/fwlink/?linkid=2109047"
set "silentArgs=/silent /install"
goto download

:: ============================================================
:: BRAVE
:: ============================================================

:brave
set "browserName=Brave"
set "fileName=BraveBrowserSetup.exe"

if "%arch%"=="64" (
    set "url=https://laptop-updates.brave.com/latest/winx64"
) else (
    set "url=https://laptop-updates.brave.com/latest/winia32"
)

set "silentArgs="
goto download

:: ============================================================
:: FIREFOX
:: ============================================================

:firefox
set "browserName=Firefox"
set "fileName=FirefoxSetup.exe"

if "%arch%"=="64" (
    set "url=https://download.mozilla.org/?product=firefox-latest-ssl&os=win64&lang=pt-BR"
) else (
    set "url=https://download.mozilla.org/?product=firefox-latest-ssl&os=win&lang=pt-BR"
)

set "silentArgs=-ms"
goto download

:: ============================================================
:: GOOGLE CHROME - Enterprise Stable (MSI offline)
:: ============================================================

:chrome
set "browserName=Google Chrome Enterprise"

if "%arch%"=="64" (
    set "fileName=GoogleChromeStandaloneEnterprise64.msi"
    set "url=https://dl.google.com/chrome/install/googlechromestandaloneenterprise64.msi"
) else (
    set "fileName=GoogleChromeStandaloneEnterprise.msi"
    set "url=https://dl.google.com/chrome/install/googlechromestandaloneenterprise.msi"
)

:: Instalacao silenciosa padrao do MSI Enterprise
set "silentArgs=/qn /norestart"
goto download

:: ============================================================
:: OPERA
:: ============================================================

:opera
set "browserName=Opera"
set "fileName=OperaSetup.exe"
set "url=https://download.opera.com/download/get/?partner=www&opsys=Windows"
set "silentArgs= /silent /allusers=1 /launchbrowser=0 /setdefaultbrowser=0"
goto download

:: ============================================================
:: DUCKDUCKGO
:: ============================================================

:duckduckgo
set "browserName=DuckDuckGo"
set "fileName=DuckDuckGo.msixbundle"
set "url=https://staticcdn.duckduckgo.com/windows-desktop-browser/help-pages/DuckDuckGo.msixbundle"
goto duckduckgo_install

:duckduckgo_install
cls
echo Baixando %browserName%...

curl.exe -fL --retry 2 --output "%downloadDir%\%fileName%" "%url%"

if errorlevel 1 goto download_error

echo.
echo Instalando %browserName%...

powershell -NoProfile -Command ^
 "Add-AppxPackage -Path '%downloadDir%\%fileName%'"

if errorlevel 1 goto install_error

echo.
echo Instalacao solicitada com sucesso.
pause
goto menu

:: ============================================================
:: LIBREWOLF
:: ============================================================

:librewolf
set "browserName=LibreWolf"
set "fileName=LibreWolfSetup.exe"

if "%arch%"=="64" (
    set "url=https://dl.librewolf.net/librewolf/158.0-1/librewolf-158.0-1-windows-x86_64-setup.exe"
) else (
    echo.
    echo LibreWolf nao oferece instalador oficial para Windows 32-bit.
    echo Use uma maquina 64-bit ou a versao portatil.
    pause
    goto menu
)

set "silentArgs="
goto download

:: ============================================================
:: SLIMJET
:: ============================================================

:slimjet
set "browserName=Slimjet"

if "%arch%"=="64" (
    set "fileName=SlimjetSetup64.exe"
    set "url=https://www.slimjet.com/release/sjtsetup_x64.exe"
) else (
    set "fileName=SlimjetSetup32.exe"
    set "url=https://www.slimjet.com/release/sjtsetup_x86.exe"
)

set "silentArgs="
goto download

:: ============================================================
:: DOWNLOAD E INSTALACAO
:: ============================================================

:download
cls
echo ============================================
echo Navegador: %browserName%
echo Arquitetura do Windows: %arch% bits
echo ============================================
echo.
echo URL:
echo %url%
echo.
echo Baixando instalador...

curl.exe -fL --retry 2 --output "%downloadDir%\%fileName%" "%url%"

if errorlevel 1 goto download_error

if not exist "%downloadDir%\%fileName%" goto download_error

for %%F in ("%downloadDir%\%fileName%") do (
    if %%~zF LEQ 0 goto download_error
)

echo.
echo Download concluido:
echo "%downloadDir%\%fileName%"
echo.

echo Verificando assinatura digital do instalador...

powershell -NoProfile -Command ^
 "$s = Get-AuthenticodeSignature -LiteralPath '%downloadDir%\%fileName%'; if ($s.Status -eq 'Valid') { Write-Host 'Assinatura digital valida.'; exit 0 } else { Write-Host ('Assinatura: ' + $s.Status); exit 1 }"

if errorlevel 1 (
    echo.
    echo AVISO: nao foi possivel confirmar uma assinatura digital valida.
    echo Por seguranca, a instalacao automatica foi interrompida.
    echo Verifique o arquivo no site oficial do fabricante.
    pause
    goto menu
)

echo.
echo Iniciando instalador de %browserName%...
echo.

:: Tratamento especial para MSI do Chrome
echo %fileName% | findstr /i ".msi" >nul
if not errorlevel 1 (
    start /wait msiexec.exe /i "%downloadDir%\%fileName%" %silentArgs%
) else (
    if defined silentArgs (
        start /wait "" "%downloadDir%\%fileName%" %silentArgs%
    ) else (
        start /wait "" "%downloadDir%\%fileName%"
    )
)

set "installResult=%errorlevel%"

if not "%installResult%"=="0" (
    echo.
    echo O instalador retornou o codigo %installResult%.
    echo Isso pode indicar erro ou cancelamento.
    echo Verifique o resultado antes de tentar novamente.
    pause
    goto menu
)

echo.
echo O instalador foi encerrado.
echo Verifique se %browserName% foi instalado corretamente.
pause
goto menu

:: ============================================================
:: ERROS
:: ============================================================

:download_error
echo.
echo ERRO: falha no download de %browserName%.
echo Verifique a conexao com a internet e a URL.
echo.
pause
goto menu

:install_error
echo.
echo ERRO: nao foi possivel instalar %browserName%.
echo Verifique os requisitos e as mensagens do Windows.
echo.
pause
goto menu

:: ============================================================
:: SAIR
:: ============================================================

:sair
echo.
echo Encerrando o programa...
popd
endlocal
exit /b 0
