@echo off
setlocal
title Instalador de gerenciadores de download

rem ---- Detecta versao e arquitetura do Windows ----
set "MAJOR=0"
set "MINOR=0"
set "BUILD=0"
for /f "tokens=1-3" %%a in ('powershell -NoProfile -Command "$v=[Environment]::OSVersion.Version; '{0} {1} {2}' -f $v.Major,$v.Minor,$v.Build"') do (
    set "MAJOR=%%a"
    set "MINOR=%%b"
    set "BUILD=%%c"
)
set "ARQ=%PROCESSOR_ARCHITECTURE%"
if defined PROCESSOR_ARCHITEW6432 set "ARQ=%PROCESSOR_ARCHITEW6432%"

set /a NT=MAJOR*10+MINOR
set "NOME=Windows %MAJOR%.%MINOR%"
if %NT%==61 set "NOME=Windows 7"
if %NT%==62 set "NOME=Windows 8"
if %NT%==63 set "NOME=Windows 8.1"
if %NT%==100 set "NOME=Windows 10"
if %NT%==100 if %BUILD% GEQ 22000 set "NOME=Windows 11"

rem ---- Define o que e compativel ----
set "OK_FDM="
set "OK_JD="
set "OK_AB="
set "FDM=x86"
if %NT% GEQ 61 set "OK_FDM=1"
if %NT% GEQ 61 set "OK_JD=1"
if /i "%ARQ%"=="AMD64" set "FDM=x64"
if /i "%ARQ%"=="ARM64" if %BUILD% GEQ 22000 set "FDM=x64"
set "AB="
if /i "%ARQ%"=="AMD64" set "AB=x64"
if /i "%ARQ%"=="ARM64" set "AB=arm64"
if %NT% GEQ 100 if defined AB set "OK_AB=1"

set "T1=Free Download Manager (%FDM%)"
set "T2=JDownloader 2 (abre o site oficial)"
set "T3=AB Download Manager (%AB%)"
if not defined OK_FDM set "T1=Free Download Manager [INDISPONIVEL: requer Windows 7+]"
if not defined OK_JD set "T2=JDownloader 2 [INDISPONIVEL: requer Windows 7+]"
if not defined OK_AB set "T3=AB Download Manager [INDISPONIVEL: requer Windows 10+ 64 bits]"

:menu
cls
echo ====================================================
echo   Sistema: %NOME% - %ARQ% (build %BUILD%)
echo ====================================================
echo   [1] %T1%
echo   [2] %T2%
echo   [3] %T3%
echo   [0] Sair
echo ====================================================
choice /c 1230 /n /m "Escolha uma opcao: "

if errorlevel 4 exit /b 0
if errorlevel 3 goto ab
if errorlevel 2 goto jd

:fdm
if not defined OK_FDM goto incompativel
set "arquivo=%TEMP%\fdm_%FDM%_setup.exe"
del "%arquivo%" >nul 2>&1
echo Baixando...
powershell -NoProfile -Command "$ErrorActionPreference='Stop'; [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]3072; (New-Object Net.WebClient).DownloadFile('https://files2.freedownloadmanager.org/6/latest/fdm_%FDM%_setup.exe', $env:arquivo)"
if errorlevel 1 goto erro
goto executar

:ab
if not defined OK_AB goto incompativel
set "arquivo=%TEMP%\abdm_%AB%_setup.exe"
del "%arquivo%" >nul 2>&1
echo Baixando...
powershell -NoProfile -Command "$ErrorActionPreference='Stop'; [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]3072; $r=Invoke-RestMethod 'https://api.github.com/repos/amir1376/ab-download-manager/releases/latest'; $a=$r.assets | Where-Object {$_.name -like '*windows_%AB%.exe'} | Select-Object -First 1; if(-not $a){exit 1}; Invoke-WebRequest $a.browser_download_url -OutFile $env:arquivo -UseBasicParsing"
if errorlevel 1 goto erro

:executar
if not exist "%arquivo%" goto erro
echo Abrindo o instalador...
start /wait "" "%arquivo%"
del "%arquivo%" >nul 2>&1
pause
goto menu

:jd
if not defined OK_JD goto incompativel
start "" "https://jdownloader.org/jdownloader2"
echo Baixe a versao para o seu sistema na pagina que abriu.
pause
goto menu

:incompativel
echo.
echo Essa opcao nao e compativel com este computador.
pause
goto menu

:erro
echo.
echo Falha no download. Verifique a internet e tente novamente.
pause
goto menu
