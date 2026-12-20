@echo off
chcp 65001 >nul
title Instalador de componentes do Windows (Windows 10 1607 a 22H2)
setlocal EnableExtensions

net session >nul 2>&1
if errorlevel 1 (
    echo Solicitando permissão de administrador...
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

set "X64="
if /i "%PROCESSOR_ARCHITECTURE%"=="AMD64" set "X64=1"
if defined PROCESSOR_ARCHITEW6432 set "X64=1"

set "TMPDIR=%TEMP%\instalador_componentes"
if not exist "%TMPDIR%" mkdir "%TMPDIR%"

echo ==============================================================
echo  Instalador de componentes - Windows 10 (1607 LTSB 2016 ate 22H2)
echo ==============================================================
ver
if defined X64 (echo Sistema de 64 bits: serao instaladas as versoes x64 e x86.) else (echo Sistema de 32 bits: serao instaladas apenas as versoes x86.)
echo Os arquivos sao baixados direto dos servidores da Microsoft.
echo.

REM ---------------- Visual C++ ----------------
call :perguntar "Visual C++ 2015-2022" && (
    call :instalar "VC++ 2015-2022 x86" "https://aka.ms/vs/17/release/vc_redist.x86.exe" "vc2022_x86.exe" "/install /quiet /norestart"
    if defined X64 call :instalar "VC++ 2015-2022 x64" "https://aka.ms/vs/17/release/vc_redist.x64.exe" "vc2022_x64.exe" "/install /quiet /norestart"
)

call :perguntar "Visual C++ 2013" && (
    call :instalar "VC++ 2013 x86" "https://aka.ms/highdpimfc2013x86enu" "vc2013_x86.exe" "/install /quiet /norestart"
    if defined X64 call :instalar "VC++ 2013 x64" "https://aka.ms/highdpimfc2013x64enu" "vc2013_x64.exe" "/install /quiet /norestart"
)

call :perguntar "Visual C++ 2012" && (
    call :instalar "VC++ 2012 x86" "https://download.microsoft.com/download/1/6/B/16B06F60-3B20-4FF2-B699-5E9B7962F9AE/VSU_4/vcredist_x86.exe" "vc2012_x86.exe" "/install /quiet /norestart"
    if defined X64 call :instalar "VC++ 2012 x64" "https://download.microsoft.com/download/1/6/B/16B06F60-3B20-4FF2-B699-5E9B7962F9AE/VSU_4/vcredist_x64.exe" "vc2012_x64.exe" "/install /quiet /norestart"
)

call :perguntar "Visual C++ 2010 SP1" && (
    call :instalar "VC++ 2010 x86" "https://download.microsoft.com/download/1/6/5/165255E7-1014-4D0A-B094-B6A430A6BFFC/vcredist_x86.exe" "vc2010_x86.exe" "/q /norestart"
    if defined X64 call :instalar "VC++ 2010 x64" "https://download.microsoft.com/download/1/6/5/165255E7-1014-4D0A-B094-B6A430A6BFFC/vcredist_x64.exe" "vc2010_x64.exe" "/q /norestart"
)

REM ---------------- .NET Framework ----------------
call :perguntar ".NET Framework 4.8 (o Windows 10 1607 vem com a 4.6.2)" && (
    call :instalar ".NET Framework 4.8" "https://go.microsoft.com/fwlink/?linkid=2088631" "ndp48.exe" "/q /norestart"
)

call :perguntar ".NET Framework 3.5 (programas antigos)" && (
    echo.
    echo Ativando o .NET Framework 3.5 pelo Windows Update...
    dism /online /enable-feature /featurename:NetFx3 /all /norestart
)

REM ---------------- .NET moderno (Desktop Runtime) ----------------
call :perguntar ".NET Desktop Runtime 10" && call :dotnet 10.0
call :perguntar ".NET Desktop Runtime 9" && call :dotnet 9.0
call :perguntar ".NET Desktop Runtime 8" && call :dotnet 8.0
call :perguntar ".NET Desktop Runtime 6 (versao antiga, sem suporte)" && call :dotnet 6.0

REM ---------------- DirectX ----------------
call :perguntar "DirectX End-User Runtime Junho 2010 (jogos antigos)" && (
    echo.
    echo Baixando DirectX...
    call :baixar "https://download.microsoft.com/download/8/4/A/84A35BF1-DAFE-4AE8-82AF-AD2AE20B6B14/directx_Jun2010_redist.exe" "directx.exe"
    if exist "%TMPDIR%\directx.exe" (
        if exist "%TMPDIR%\dx" rmdir /s /q "%TMPDIR%\dx"
        "%TMPDIR%\directx.exe" /Q /T:"%TMPDIR%\dx"
        "%TMPDIR%\dx\DXSETUP.exe" /silent
        echo DirectX: concluido.
    )
)

rmdir /s /q "%TMPDIR%" >nul 2>&1
echo.
echo ==============================================================
echo  Concluido. Reinicie o computador se algum instalador pediu.
echo ==============================================================
pause
exit /b

REM ============================================================
:perguntar
echo.
choice /c SN /n /m "Deseja instalar %~1? [S/N] "
if errorlevel 2 exit /b 1
exit /b 0

:baixar
powershell -NoProfile -ExecutionPolicy Bypass -Command "try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12; (New-Object Net.WebClient).DownloadFile('%~1','%TMPDIR%\%~2') } catch { Write-Host ('Falha no download: ' + $_.Exception.Message) -ForegroundColor Red; exit 1 }"
exit /b

:instalar
echo.
echo Baixando %~1...
call :baixar "%~2" "%~3"
if not exist "%TMPDIR%\%~3" (
    echo Nao foi possivel baixar %~1. Verifique a internet.
    exit /b 1
)
echo Instalando %~1...
"%TMPDIR%\%~3" %~4
set "RC=%errorlevel%"
if "%RC%"=="0" echo %~1: concluido.
if "%RC%"=="3010" echo %~1: concluido, reinicio necessario.
if "%RC%"=="1638" echo %~1: ja existe uma versao igual ou mais nova.
if "%RC%"=="1641" echo %~1: concluido, reinicio necessario.
if not "%RC%"=="0" if not "%RC%"=="3010" if not "%RC%"=="1638" if not "%RC%"=="1641" echo %~1: terminou com o codigo %RC%.
del "%TMPDIR%\%~3" >nul 2>&1
exit /b

:dotnet
call :instalar ".NET Desktop Runtime %~1 x86" "https://aka.ms/dotnet/%~1/windowsdesktop-runtime-win-x86.exe" "dotnet%~1_x86.exe" "/install /quiet /norestart"
if defined X64 call :instalar ".NET Desktop Runtime %~1 x64" "https://aka.ms/dotnet/%~1/windowsdesktop-runtime-win-x64.exe" "dotnet%~1_x64.exe" "/install /quiet /norestart"
exit /b
