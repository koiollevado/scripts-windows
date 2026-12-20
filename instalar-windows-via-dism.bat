@echo off
setlocal EnableExtensions EnableDelayedExpansion
chcp 850 >nul
title Instalador do Windows via DISM
cls
echo ==============================================
echo    INSTALADOR DO WINDOWS VIA DISM
echo ==============================================
echo.

set "DISMOK="
if exist "%SystemRoot%\System32\dism.exe" set "DISMOK=1"
if exist "%SystemRoot%\System32\Dism\dism.exe" set "DISMOK=1"
if not defined DISMOK (
    echo ERRO: DISM nao encontrado.
    echo Execute este script no prompt do instalador do Windows ^(Shift+F10^).
    pause
    exit /b 1
)

set "USB=%~d0"
set "DP=%TEMP%\dp.txt"
if not defined TEMP set "DP=X:\dp.txt"

:: ---------- 1. Modo de boot ----------
set "FW="
set "MODO="
for /f "tokens=3" %%A in ('reg query HKLM\System\CurrentControlSet\Control /v PEFirmwareType 2^>nul ^| find "PEFirmwareType"') do set "FW=%%A"
if "%FW%"=="0x1" set "MODO=BIOS"
if "%FW%"=="0x2" set "MODO=UEFI"

if defined MODO (
    echo Modo de boot detectado: %MODO%
    set /p "TROCA=Pressione ENTER para aceitar ou digite U ^(UEFI^) / B ^(BIOS^): "
    if /i "!TROCA!"=="U" set "MODO=UEFI"
    if /i "!TROCA!"=="B" set "MODO=BIOS"
) else (
    echo Nao foi possivel detectar o modo de boot.
    set /p "TROCA=Digite U para UEFI/GPT ou B para BIOS/MBR: "
    if /i "!TROCA!"=="U" set "MODO=UEFI"
    if /i "!TROCA!"=="B" set "MODO=BIOS"
)
if not defined MODO (
    echo Opcao invalida.
    goto :ERRO
)

:: ---------- 2. Letras livres para as particoes ----------
set "LW="
set "LS="
for %%L in (W S V T R Q P O) do (
    if not exist %%L:\ (
        if not defined LW (
            set "LW=%%L"
        ) else (
            if not defined LS set "LS=%%L"
        )
    )
)
if not defined LW goto :ERRO
if not defined LS goto :ERRO

:: ---------- 3. Disco de destino ----------
echo.
echo ---------- DISCOS DISPONIVEIS ----------
echo list disk > "%DP%"
diskpart /s "%DP%"
echo.
echo ATENCAO: o disco escolhido sera TOTALMENTE APAGADO.
echo O pendrive e a unidade %USB%  - nao escolha o disco dele.
echo.
set "DISCO="
set /p "DISCO=Numero do disco de destino: "
set "NAODIG="
if not defined DISCO set "NAODIG=1"
for /f "delims=0123456789" %%A in ("%DISCO%") do set "NAODIG=1"
if defined NAODIG (
    echo Numero de disco invalido.
    goto :ERRO
)

:: ---------- 4. Imagem de origem ----------
echo.
echo Procurando imagens ^(.wim / .esd^)...
set N=0
for %%D in (C D E F G H I J K L M N O P Q R S T U V W Y Z) do (
    for %%F in ("%%D:\sources\install.wim" "%%D:\sources\install.esd" "%%D:\*.wim" "%%D:\*.esd" "%%D:\images\*.wim") do (
        if exist "%%~F" (
            set /a N+=1
            set "IMG!N!=%%~F"
        )
    )
)

echo.
echo ---------- IMAGENS ENCONTRADAS ----------
if %N% GTR 0 (
    for /l %%I in (1,1,%N%) do echo   %%I - !IMG%%I!
)
echo   0 - Digitar caminho manualmente
echo.
set "ESC="
set /p "ESC=Escolha a origem da imagem: "
set "IMG="
if "%ESC%"=="0" (
    set /p "IMG=Caminho completo da imagem: "
) else (
    set "IMG=!IMG%ESC%!"
)
if not defined IMG (
    echo Origem invalida.
    goto :ERRO
)
if not exist "%IMG%" (
    echo Arquivo nao encontrado: %IMG%
    goto :ERRO
)

:: ---------- 5. Edicao (indice) ----------
echo.
echo ---------- EDICOES NA IMAGEM ----------
dism /Get-WimInfo /WimFile:"%IMG%"
echo.
set "IDX="
set /p "IDX=Numero do indice da edicao: "
set "NAODIG="
if not defined IDX set "NAODIG=1"
for /f "delims=0123456789" %%A in ("%IDX%") do set "NAODIG=1"
if defined NAODIG (
    echo Indice invalido.
    goto :ERRO
)

:: ---------- 6. Opcionais ----------
echo.
set "DRV="
set /p "DRV=Pasta de drivers para injetar ^(ENTER para pular^): "
if defined DRV if not exist "%DRV%\" (
    echo Pasta de drivers nao encontrada. Ignorando.
    set "DRV="
)

set "UNA="
if exist "%USB%\unattend.xml" set "UNA=%USB%\unattend.xml"
if defined UNA (
    echo Arquivo de respostas encontrado: !UNA!
    set /p "USAUNA=Usar este arquivo? ^(S/N^): "
    if /i not "!USAUNA!"=="S" set "UNA="
) else (
    set /p "UNA=Caminho do unattend.xml ^(ENTER para pular^): "
    if defined UNA if not exist "!UNA!" (
        echo Arquivo nao encontrado. Ignorando.
        set "UNA="
    )
)

:: ---------- 7. Confirmacao ----------
echo.
echo ==============================================
echo   RESUMO
echo ==============================================
echo   Modo de boot : %MODO%
echo   Disco destino: %DISCO%  ^(sera APAGADO^)
echo   Imagem       : %IMG%
echo   Indice       : %IDX%
if defined DRV echo   Drivers      : %DRV%
if defined UNA echo   Unattend     : %UNA%
echo ==============================================
echo.
set "OK="
set /p "OK=Digite SIM para iniciar a instalacao: "
if /i not "%OK%"=="SIM" (
    echo Cancelado pelo usuario.
    pause
    exit /b 0
)

:: ---------- 8. Particionamento ----------
echo.
echo [1/5] Particionando o disco %DISCO%...
if "%MODO%"=="UEFI" (
    > "%DP%" echo select disk %DISCO%
    >> "%DP%" echo clean
    >> "%DP%" echo convert gpt
    >> "%DP%" echo create partition efi size=260
    >> "%DP%" echo format quick fs=fat32 label="EFI"
    >> "%DP%" echo assign letter=%LS%
    >> "%DP%" echo create partition msr size=16
    >> "%DP%" echo create partition primary
    >> "%DP%" echo format quick fs=ntfs label="Windows"
    >> "%DP%" echo assign letter=%LW%
) else (
    > "%DP%" echo select disk %DISCO%
    >> "%DP%" echo clean
    >> "%DP%" echo convert mbr
    >> "%DP%" echo create partition primary size=500
    >> "%DP%" echo format quick fs=ntfs label="Sistema"
    >> "%DP%" echo active
    >> "%DP%" echo assign letter=%LS%
    >> "%DP%" echo create partition primary
    >> "%DP%" echo format quick fs=ntfs label="Windows"
    >> "%DP%" echo assign letter=%LW%
)
>> "%DP%" echo exit
diskpart /s "%DP%"
if not exist %LW%:\ (
    echo ERRO: falha ao criar as particoes.
    goto :ERRO
)

:: ---------- 9. Aplicar imagem ----------
echo.
echo [2/5] Aplicando a imagem ^(pode demorar alguns minutos^)...
dism /Apply-Image /ImageFile:"%IMG%" /Index:%IDX% /ApplyDir:%LW%:\
if errorlevel 1 (
    echo ERRO: falha ao aplicar a imagem.
    goto :ERRO
)

:: ---------- 10. Boot ----------
echo.
echo [3/5] Criando arquivos de boot...
bcdboot %LW%:\Windows /s %LS%: /f %MODO%
if errorlevel 1 (
    echo ERRO: falha ao criar o boot.
    goto :ERRO
)

:: ---------- 11. Drivers ----------
echo.
if defined DRV (
    echo [4/5] Injetando drivers...
    dism /Image:%LW%:\ /Add-Driver /Driver:"%DRV%" /Recurse
) else (
    echo [4/5] Drivers: pulado.
)

:: ---------- 12. Unattend ----------
echo.
if defined UNA (
    echo [5/5] Copiando arquivo de respostas...
    mkdir %LW%:\Windows\Panther >nul 2>&1
    copy /y "%UNA%" %LW%:\Windows\Panther\unattend.xml >nul
) else (
    echo [5/5] Unattend: pulado.
)

echo.
echo ==============================================
echo   INSTALACAO CONCLUIDA COM SUCESSO
echo ==============================================
echo Remova o pendrive antes do boot.
pause
wpeutil reboot
exit /b 0

:ERRO
echo.
echo *** Processo interrompido. Nada mais foi executado. ***
pause
exit /b 1
