@echo off
setlocal EnableDelayedExpansion
title Ferramenta de Reparo do Windows v3
color 0A

:: ============================================================
:: Verifica privilegios de administrador
:: ============================================================
net session >nul 2>&1
if %errorLevel% neq 0 (
    echo [ERRO] Este script precisa ser executado como Administrador.
    pause
    exit /b 1
)

:: ============================================================
:: CONFIGURACAO DO LOG
:: ============================================================
for /f "tokens=1-4 delims=/ " %%a in ("%date%") do set "DATA=%%c-%%b-%%a"
for /f "tokens=1-3 delims=:.," %%a in ("%time%") do set "HORA=%%a-%%b-%%c"
set "HORA=!HORA: =0!"
set "LOG_FILE=%TEMP%\ReparoWindows_!DATA!_!HORA!.log"

set "SCRIPT_DIR=%~dp0"
if exist "!SCRIPT_DIR!" (
    echo teste > "!SCRIPT_DIR!\_teste_log.tmp" 2>nul
    if exist "!SCRIPT_DIR!\_teste_log.tmp" (
        del "!SCRIPT_DIR!\_teste_log.tmp" >nul 2>&1
        set "LOG_FILE=!SCRIPT_DIR!ReparoWindows_!DATA!_!HORA!.log"
    )
)

echo ============================================================ > "!LOG_FILE!"
echo  Ferramenta de Reparo do Windows v3 - LOG DE EXECUCAO     >> "!LOG_FILE!"
echo  Inicio: %date% %time%                                     >> "!LOG_FILE!"
echo  Maquina: %COMPUTERNAME%                                   >> "!LOG_FILE!"
echo  Usuario: %USERNAME%                                       >> "!LOG_FILE!"
echo  Arquitetura: %PROCESSOR_ARCHITECTURE%                     >> "!LOG_FILE!"
echo ============================================================ >> "!LOG_FILE!"
echo. >> "!LOG_FILE!"

echo [LOG] Registrando em: !LOG_FILE!
echo.
call :Log "Script iniciado."
timeout /t 2 >nul

:: ============================================================
:: Variaveis globais
:: ============================================================
set "WINDRIVE="
set "WINDRIVE_LETTER="
set "TEMP_SCRIPT=%TEMP%\detect_diskpart.txt"
set "TEMP_DPOUT=%TEMP%\diskpart_out.txt"
set "FIRMWARE=BIOS"

:: ============================================================
:: FUNCAO: Log (grava mensagem com timestamp)
:: ============================================================
:Log
echo [%date% %time%] %~1 >> "!LOG_FILE!"
echo [%date% %time%] %~1
exit /b 0

:: ============================================================
:: FUNCAO: Executa comando e registra no log
:: ============================================================
:RunCmd
set "DESC=%~1"
shift
call :Log ">> EXECUTANDO: !DESC!"
call :Log "   Comando: %*"
echo. >> "!LOG_FILE!"
%* >> "!LOG_FILE!" 2>&1
set "RC=%errorLevel%"
call :Log "<< RESULTADO: !DESC! - Codigo de saida: !RC!"
echo. >> "!LOG_FILE!"
echo. >> "!LOG_FILE!"
exit /b !RC!

:: ============================================================
:: FUNCAO: Detectar firmware (UEFI ou BIOS)
:: ============================================================
:DetectarFirmware
set "FIRMWARE=BIOS"
for /f "tokens=2 delims= " %%a in ('bcdedit /enum {current} 2^>nul ^| findstr /i "path"') do (
    echo %%a | findstr /i "winload.efi" >nul && set "FIRMWARE=UEFI"
    echo %%a | findstr /i "winload.exe" >nul && set "FIRMWARE=BIOS"
)
exit /b 0

:: ============================================================
:: DETECCAO DE INSTALACOES DO WINDOWS
:: ============================================================
:DetectarWindows
cls
call :Log "===== DETECCAO DE INSTALACOES DO WINDOWS ====="
echo ============================================================
echo   DETECTANDO INSTALACOES DO WINDOWS...
echo ============================================================
echo.
echo Aguarde, escaneando volumes...
echo.

> "%TEMP_SCRIPT%" echo list volume
>> "%TEMP_SCRIPT%" echo exit
diskpart /s "%TEMP_SCRIPT%" > "%TEMP_DPOUT%" 2>&1
del "%TEMP_SCRIPT%" >nul 2>&1

call :Log "Saida do diskpart list volume:"
type "%TEMP_DPOUT%" >> "!LOG_FILE!"
echo ------------------------------------------------------------
type "%TEMP_DPOUT%"
echo ------------------------------------------------------------
echo.

set "FOUND=0"
set "CONTADOR=0"

for %%D in (C D E F G H I J K L M N O P Q R S T U V W X Y Z) do (
    if exist "%%D:\Windows\System32\config\SYSTEM" (
        set /a CONTADOR+=1
        set "WINDRIVE_!CONTADOR!=%%D:"
        echo   [!CONTADOR!] Instalacao do Windows encontrada em: %%D:\
        call :Log "Instalacao detectada: %%D:"
        set "FOUND=1"
    )
)
echo.

if "!FOUND!"=="0" (
    color 0C
    call :Log "[ALERTA] Nenhuma instalacao do Windows encontrada."
    echo ============================================================
    echo   [ALERTA] NENHUMA INSTALACAO DO WINDOWS FOI ENCONTRADA!
    echo ============================================================
    echo.
    echo Possiveis causas:
    echo   - O disco nao esta montado ou esta desconectado.
    echo   - Os drivers de armazenamento nao foram carregados no WinRE.
    echo   - A instalacao do Windows esta severamente corrompida.
    echo.
    echo Recomendacoes:
    echo   1. Verifique se o disco esta fisicamente conectado.
    echo   2. No WinRE, use "Carregar driver" para adicionar drivers.
    echo   3. Tente o comando manual: diskpart ^> list volume
    echo.
    color 0A
    pause
    exit /b 1
)

if "!CONTADOR!"=="1" (
    set "WINDRIVE=!WINDRIVE_1!"
    set "WINDRIVE_LETTER=!WINDRIVE:~0,1!"
    call :Log "Instalacao unica selecionada automaticamente: !WINDRIVE!"
    echo Instalacao unica detectada. Usando automaticamente: !WINDRIVE!
    echo.
    timeout /t 2 >nul
    goto MenuPrincipal
)

echo Multiplas instalacoes encontradas. Selecione a desejada:
echo.
for /L %%i in (1,1,!CONTADOR!) do (
    echo   [%%i] !WINDRIVE_%%i!
)
echo.
set /p "ESCOLHA=Digite o numero da instalacao: "

set "VALIDA=0"
for /L %%i in (1,1,!CONTADOR!) do (
    if "!ESCOLHA!"=="%%i" (
        set "WINDRIVE=!WINDRIVE_%%i!"
        set "WINDRIVE_LETTER=!WINDRIVE:~0,1!"
        set "VALIDA=1"
    )
)

if "!VALIDA!"=="0" (
    call :Log "Opcao invalida na selecao de instalacao."
    echo [ERRO] Opcao invalida. Retornando a deteccao...
    timeout /t 2 >nul
    goto DetectarWindows
)

call :Log "Instalacao selecionada: !WINDRIVE!"
echo.
echo Instalacao selecionada: !WINDRIVE!
echo.
timeout /t 2 >nul
goto MenuPrincipal

:: ============================================================
:: MENU PRINCIPAL
:: ============================================================
:MenuPrincipal
cls
color 0A
call :DetectarFirmware
echo ============================================================
echo        FERRAMENTA DE REPARO DO WINDOWS - MENU
echo ============================================================
echo   Instalacao do Windows : !WINDRIVE!
echo   Firmware detectado    : !FIRMWARE!
echo   Log da sessao         : !LOG_FILE!
echo ============================================================
echo.
echo   [1]  Verificar disco (CHKDSK /f /r)
echo   [2]  Reparar imagem do Windows (DISM RestoreHealth)
echo   [3]  Verificar arquivos de sistema (SFC /scannow)
echo   [4]  Reparar inicializacao (bootrec)
echo   [5]  Limpeza de disco (cleanmgr)
echo   [6]  Limpeza de componentes antigos (DISM StartComponentCleanup)
echo   [7]  Executar TODOS os reparos na ordem recomendada
echo   [8]  Redetectar instalacao do Windows
echo   [9]  Abrir Prompt de Comando manual
echo   [10] REPARO DE BOOT UEFI (montar EFI + bcdboot)
echo   [11] Abrir pasta do log
echo   [12] VERIFICAR SAUDE DO DISCO (HD/SSD - SMART)
echo   [0]  Sair
echo.
echo ============================================================
set /p "OPCAO=Escolha uma opcao: "

if "!OPCAO!"=="1"  goto Opcao_CHKDSK
if "!OPCAO!"=="2"  goto Opcao_DISM
if "!OPCAO!"=="3"  goto Opcao_SFC
if "!OPCAO!"=="4"  goto Opcao_BOOTREC
if "!OPCAO!"=="5"  goto Opcao_CLEANMGR
if "!OPCAO!"=="6"  goto Opcao_DISM_CLEANUP
if "!OPCAO!"=="7"  goto Opcao_TODOS
if "!OPCAO!"=="8"  goto DetectarWindows
if "!OPCAO!"=="9"  goto Opcao_CMD
if "!OPCAO!"=="10" goto Opcao_UEFI
if "!OPCAO!"=="11" goto Opcao_AbrirLog
if "!OPCAO!"=="12" goto Opcao_DiskHealth
if "!OPCAO!"=="0"  goto Fim

call :Log "Opcao invalida: !OPCAO!"
echo [ERRO] Opcao invalida!
timeout /t 2 >nul
goto MenuPrincipal

:: ============================================================
:: OPCAO 1 - CHKDSK
:: ============================================================
:Opcao_CHKDSK
cls
call :Log "===== OPCAO 1: CHKDSK ====="
echo ============================================================
echo   VERIFICACAO DE DISCO - CHKDSK /f /r
echo ============================================================
echo Unidade alvo: !WINDRIVE!
echo ATENCAO: Pode levar horas em discos grandes.
echo.
pause
call :RunCmd "CHKDSK !WINDRIVE! /f /r" chkdsk !WINDRIVE! /f /r
echo.
pause
goto MenuPrincipal

:: ============================================================
:: OPCAO 2 - DISM RestoreHealth (OFFLINE)
:: ============================================================
:Opcao_DISM
cls
call :Log "===== OPCAO 2: DISM RestoreHealth (offline) ====="
echo ============================================================
echo   REPARO DA IMAGEM - DISM /Cleanup-Image /RestoreHealth
echo ============================================================
echo Unidade alvo: !WINDRIVE!
echo.
pause
call :RunCmd "DISM RestoreHealth em !WINDRIVE!" dism /Image:!WINDRIVE!\ /Cleanup-Image /RestoreHealth
echo.
pause
goto MenuPrincipal

:: ============================================================
:: OPCAO 3 - SFC /scannow (OFFLINE)
:: ============================================================
:Opcao_SFC
cls
call :Log "===== OPCAO 3: SFC /scannow (offline) ====="
echo ============================================================
echo   VERIFICADOR DE ARQUIVOS DE SISTEMA - SFC /scannow
echo ============================================================
echo Unidade alvo: !WINDRIVE!
echo.
pause
call :RunCmd "SFC offline em !WINDRIVE!" sfc /scannow /offbootdir=!WINDRIVE!\ /offwindir=!WINDRIVE!\windows
echo.
pause
goto MenuPrincipal

:: ============================================================
:: OPCAO 4 - BOOTREC
:: ============================================================
:Opcao_BOOTREC
cls
call :Log "===== OPCAO 4: BOOTREC ====="
echo ============================================================
echo   REPARO DE INICIALIZACAO - BOOTREC
echo ============================================================
echo Unidade alvo: !WINDRIVE!
echo.
echo Serao executados: /fixmbr, /fixboot, /scanos, /rebuildbcd
echo ATENCAO: /rebuildbcd pode pedir confirmacao "Adicionar
echo          instalacao a lista de inicializacao? [S/N]".
echo.
pause

call :RunCmd "bootrec /fixmbr"   bootrec /fixmbr
call :RunCmd "bootrec /fixboot"  bootrec /fixboot
call :RunCmd "bootrec /scanos"   bootrec /scanos
call :RunCmd "bootrec /rebuildbcd" bootrec /rebuildbcd

echo.
pause
goto MenuPrincipal

:: ============================================================
:: OPCAO 5 - CLEANMGR
:: ============================================================
:Opcao_CLEANMGR
cls
call :Log "===== OPCAO 5: CLEANMGR ====="
echo ============================================================
echo   LIMPEZA DE DISCO - cleanmgr
echo ============================================================
echo Unidade alvo: !WINDRIVE!  (letra: !WINDRIVE_LETTER!)
echo.
pause
call :RunCmd "cleanmgr /d !WINDRIVE_LETTER!" cleanmgr /d !WINDRIVE_LETTER!
echo.
pause
goto MenuPrincipal

:: ============================================================
:: OPCAO 6 - DISM StartComponentCleanup
:: ============================================================
:Opcao_DISM_CLEANUP
cls
call :Log "===== OPCAO 6: DISM StartComponentCleanup ====="
echo ============================================================
echo   LIMPEZA DE COMPONENTES - DISM /StartComponentCleanup
echo ============================================================
echo Unidade alvo: !WINDRIVE!
echo.
echo ATENCAO: NAO PODE SER REVERTIDO.
echo.
pause
call :RunCmd "DISM StartComponentCleanup em !WINDRIVE!" dism /Image:!WINDRIVE!\ /Cleanup-Image /StartComponentCleanup
echo.
pause
goto MenuPrincipal

:: ============================================================
:: OPCAO 7 - EXECUTAR TODOS
:: ============================================================
:Opcao_TODOS
cls
call :Log "===== OPCAO 7: REPARO COMPLETO ====="
echo ============================================================
echo   REPARO COMPLETO - TODOS OS COMANDOS
echo ============================================================
echo Unidade alvo: !WINDRIVE!
echo.
set /p "CONFIRMA=Digite S para continuar ou N para cancelar: "
if /i not "!CONFIRMA!"=="S" (
    call :Log "Reparo completo cancelado pelo usuario."
    goto MenuPrincipal
)

call :RunCmd "[1/4] CHKDSK" chkdsk !WINDRIVE! /f /r
call :RunCmd "[2/4] DISM RestoreHealth" dism /Image:!WINDRIVE!\ /Cleanup-Image /RestoreHealth
call :RunCmd "[3/4] SFC offline" sfc /scannow /offbootdir=!WINDRIVE!\ /offwindir=!WINDRIVE!\windows
call :RunCmd "[4/4a] bootrec /fixmbr" bootrec /fixmbr
call :RunCmd "[4/4b] bootrec /fixboot" bootrec /fixboot
call :RunCmd "[4/4c] bootrec /scanos" bootrec /scanos
call :RunCmd "[4/4d] bootrec /rebuildbcd" bootrec /rebuildbcd

call :Log "Reparo completo finalizado."
echo.
echo ============================================================
echo   Reparo completo finalizado. Reinicie o computador.
echo ============================================================
pause
goto MenuPrincipal

:: ============================================================
:: OPCAO 9 - PROMPT MANUAL
:: ============================================================
:Opcao_CMD
cls
call :Log "Abrindo prompt de comando manual."
echo Abrindo Prompt de Comando. Digite EXIT para voltar.
echo.
cmd /k
call :Log "Prompt de comando manual encerrado."
goto MenuPrincipal

:: ============================================================
:: OPCAO 10 - REPARO DE BOOT UEFI (EFI + bcdboot)
:: ============================================================
:Opcao_UEFI
cls
call :Log "===== OPCAO 10: REPARO DE BOOT UEFI ====="
echo ============================================================
echo   REPARO DE BOOT UEFI - MONTAR EFI + bcdboot
echo ============================================================
echo Instalacao do Windows: !WINDRIVE!
echo Firmware detectado    : !FIRMWARE!
echo.
echo Este procedimento:
echo   1. Localiza a particao EFI (FAT32) via diskpart;
echo   2. Monta a particao EFI em uma letra livre;
echo   3. Executa bcdboot para regenerar os arquivos de boot UEFI;
echo   4. Desmonta a particao EFI ao final.
echo.
if /i not "!FIRMWARE!"=="UEFI" (
    color 0E
    echo [AVISO] O firmware detectado NAO parece ser UEFI.
    echo         Este reparo e destinado a sistemas UEFI.
    echo         Prosseguir pode nao resolver o problema.
    echo.
    color 0A
)
set /p "CONFIRMA=Digite S para continuar ou N para cancelar: "
if /i not "!CONFIRMA!"=="S" (
    call :Log "Reparo UEFI cancelado pelo usuario."
    goto MenuPrincipal
)

call :Log "Localizando particao EFI..."
set "TEMP_EFI_SCRIPT=%TEMP%\efi_list.txt"
set "TEMP_EFI_OUT=%TEMP%\efi_out.txt"

> "%TEMP_EFI_SCRIPT%" echo list disk
>> "%TEMP_EFI_SCRIPT%" echo list volume
>> "%TEMP_EFI_SCRIPT%" echo exit

diskpart /s "%TEMP_EFI_SCRIPT%" > "%TEMP_EFI_OUT%" 2>&1
del "%TEMP_EFI_SCRIPT%" >nul 2>&1

call :Log "Saida do diskpart (list disk / list volume):"
type "%TEMP_EFI_OUT%" >> "!LOG_FILE!"
echo.
echo Volumes detectados:
echo ------------------------------------------------------------
type "%TEMP_EFI_OUT%"
echo ------------------------------------------------------------
echo.

set "EFI_VOL_NUM="
for /f "tokens=2" %%a in ('findstr /i "FAT32" "%TEMP_EFI_OUT%"') do (
    if not defined EFI_VOL_NUM (
        set "EFI_VOL_NUM=%%a"
        call :Log "Volume FAT32 candidato a EFI: Volume %%a"
    )
)

if not defined EFI_VOL_NUM (
    color 0C
    call :Log "[ERRO] Nenhum volume FAT32 encontrado para EFI."
    echo ============================================================
    echo   [ERRO] Nao foi possivel localizar a particao EFI (FAT32).
    echo ============================================================
    echo Verifique manualmente com: diskpart ^> list volume
    echo A particao EFI normalmente tem ~100 MB, formato FAT32.
    echo.
    color 0A
    pause
    goto MenuPrincipal
)

set "LETRA_LIVRE="
for %%L in (Z Y X W V U T S R Q P O N M L K J I H G F E) do (
    if not defined LETRA_LIVRE (
        if not exist "%%L:\" set "LETRA_LIVRE=%%L"
    )
)
if not defined LETRA_LIVRE (
    color 0C
    call :Log "[ERRO] Nenhuma letra livre encontrada para montar a EFI."
    echo [ERRO] Nenhuma letra livre encontrada.
    color 0A
    pause
    goto MenuPrincipal
)
call :Log "Letra livre escolhida para montar EFI: !LETRA_LIVRE!:"

set "TEMP_MOUNT_SCRIPT=%TEMP%\efi_mount.txt"
set "TEMP_MOUNT_OUT=%TEMP%\efi_mount_out.txt"

> "%TEMP_MOUNT_SCRIPT%" echo select volume !EFI_VOL_NUM!
>> "%TEMP_MOUNT_SCRIPT%" echo assign letter=!LETRA_LIVRE!
>> "%TEMP_MOUNT_SCRIPT%" echo exit

call :Log "Montando Volume !EFI_VOL_NUM! em !LETRA_LIVRE!:"
diskpart /s "%TEMP_MOUNT_SCRIPT%" > "%TEMP_MOUNT_OUT%" 2>&1
set "MOUNT_RC=%errorLevel%"
del "%TEMP_MOUNT_SCRIPT%" >nul 2>&1
type "%TEMP_MOUNT_OUT%" >> "!LOG_FILE!"
type "%TEMP_MOUNT_OUT%"
call :Log "Resultado da montagem: codigo !MOUNT_RC!"

timeout /t 2 >nul

if not exist "!LETRA_LIVRE!:\" (
    color 0C
    call :Log "[ERRO] Falha ao montar a particao EFI em !LETRA_LIVRE!:"
    echo ============================================================
    echo   [ERRO] Falha ao montar a particao EFI.
    echo ============================================================
    echo Verifique manualmente e tente novamente.
    color 0A
    pause
    goto MenuPrincipal
)
call :Log "Particao EFI montada com sucesso em !LETRA_LIVRE!:"

call :Log "Executando bcdboot !WINDRIVE!\Windows /s !LETRA_LIVRE!: /f UEFI"
bcdboot !WINDRIVE!\Windows /s !LETRA_LIVRE!: /f UEFI >> "!LOG_FILE!" 2>&1
set "BCDBOOT_RC=%errorLevel%"
call :Log "Resultado do bcdboot: codigo !BCDBOOT_RC!"
echo.

if "!BCDBOOT_RC!"=="0" (
    color 0A
    echo ============================================================
    echo   [OK] Arquivos de boot UEFI regravados com sucesso!
    echo ============================================================
    call :Log "[OK] bcdboot concluido com sucesso."
) else (
    color 0C
    echo ============================================================
    echo   [ALERTA] bcdboot retornou codigo !BCDBOOT_RC!
    echo ============================================================
    echo Verifique o log: !LOG_FILE!
    call :Log "[ALERTA] bcdboot falhou com codigo !BCDBOOT_RC!"
)
color 0A
echo.

call :Log "Desmontando particao EFI de !LETRA_LIVRE!:"
set "TEMP_UMOUNT_SCRIPT=%TEMP%\efi_umount.txt"
> "%TEMP_UMOUNT_SCRIPT%" echo select volume !EFI_VOL_NUM!
>> "%TEMP_UMOUNT_SCRIPT%" echo remove letter=!LETRA_LIVRE!
>> "%TEMP_UMOUNT_SCRIPT%" echo exit

diskpart /s "%TEMP_UMOUNT_SCRIPT%" >> "!LOG_FILE!" 2>&1
del "%TEMP_UMOUNT_SCRIPT%" >nul 2>&1
call :Log "Particao EFI desmontada."

echo.
echo ============================================================
echo   Reparo UEFI finalizado. Recomenda-se reiniciar.
echo ============================================================
pause
goto MenuPrincipal

:: ============================================================
:: OPCAO 11 - ABRIR PASTA DO LOG
:: ============================================================
:Opcao_AbrirLog
cls
call :Log "Abrindo pasta do log."
echo Abrindo a pasta do log no Explorer:
echo   !LOG_FILE!
echo.
explorer /select,"!LOG_FILE!"
if %errorLevel% neq 0 (
    echo [AVISO] Nao foi possivel abrir o Explorer (comum no WinRE).
    echo Use: type "!LOG_FILE!"
)
echo.
pause
goto MenuPrincipal

:: ============================================================
:: OPCAO 12 - VERIFICACAO DE SAUDE DO DISCO (HD / SSD)
:: ============================================================
:Opcao_DiskHealth
cls
call :Log "===== OPCAO 12: VERIFICACAO DE SAUDE DO DISCO ====="
echo ============================================================
echo   VERIFICACAO DE SAUDE DO DISCO (HD / SSD)
echo ============================================================
echo.

echo [1/2] Verificacao rapida nativa (wmic)...
echo ------------------------------------------------------------
call :Log "Executando wmic diskdrive get model,status"
wmic diskdrive get model,status > "%TEMP%\wmic_disk.txt" 2>&1
set "WMIC_RC=%errorLevel%"
if exist "%TEMP%\wmic_disk.txt" (
    type "%TEMP%\wmic_disk.txt"
    type "%TEMP%\wmic_disk.txt" >> "!LOG_FILE!"
    del "%TEMP%\wmic_disk.txt" >nul 2>&1
) else (
    echo [AVISO] wmic nao disponivel neste WinPE.
    call :Log "[AVISO] wmic nao disponivel."
)
echo ------------------------------------------------------------
echo Interpretacao: OK = normal; Pred Fail = falha iminente.
echo Codigo wmic: !WMIC_RC!
echo.

echo [2/2] Preparando verificacao detalhada CrystalDiskInfo...
echo.

set "CDI_EXE="
if /i "%PROCESSOR_ARCHITECTURE%"=="AMD64" set "CDI_EXE=DiskInfo64.exe"
if /i "%PROCESSOR_ARCHITECTURE%"=="x86"   set "CDI_EXE=DiskInfo32.exe"
if /i "%PROCESSOR_ARCHITECTURE%"=="ARM64" set "CDI_EXE=DiskInfoA64.exe"
if not defined CDI_EXE (
    echo [AVISO] Arquitetura desconhecida (%PROCESSOR_ARCHITECTURE%). Usando DiskInfo64.exe.
    set "CDI_EXE=DiskInfo64.exe"
)
call :Log "Arquitetura: %PROCESSOR_ARCHITECTURE% -> !CDI_EXE!"

set "CDI_DIR=%~dp0CrystalDiskInfo"
if exist "!CDI_DIR!\!CDI_EXE!" (
    call :Log "CrystalDiskInfo encontrado localmente: !CDI_DIR!\!CDI_EXE!"
    goto ExecutarCDI
)

echo CrystalDiskInfo nao encontrado localmente. Tentando download...
echo (WinPE pode nao ter rede; se falhar, sera usado apenas o wmic acima.)
echo.

ping -n 1 -w 2000 sourceforge.net >nul 2>&1
if errorlevel 1 (
    color 0E
    echo [AVISO] Rede indisponivel. Pulando download do CrystalDiskInfo.
    call :Log "[AVISO] Rede indisponivel, pulando download do CDI."
    color 0A
    goto FimDiskHealth
)

set "CDI_ZIP=%TEMP%\CrystalDiskInfo.zip"
set "CDI_URL=https://sourceforge.net/projects/crystaldiskinfo/files/9.9.3/CrystalDiskInfo9_9_3.zip/download"

echo Baixando CrystalDiskInfo 9.9.3...
call :Log "Baixando CrystalDiskInfo: !CDI_URL!"
powershell -NoProfile -Command "try { Invoke-WebRequest -Uri '!CDI_URL!' -OutFile '!CDI_ZIP!' -UseBasicParsing -TimeoutSec 60; exit 0 } catch { exit 1 }" >> "!LOG_FILE!" 2>&1

if errorlevel 1 (
    color 0E
    echo [AVISO] Falha no download. Pulando verificacao detalhada.
    call :Log "[AVISO] Falha no download do CrystalDiskInfo."
    color 0A
    goto FimDiskHealth
)

echo Extraindo...
call :Log "Extraindo CrystalDiskInfo em !CDI_DIR!"
powershell -NoProfile -Command "Expand-Archive -Path '!CDI_ZIP!' -DestinationPath '!CDI_DIR!' -Force" >> "!LOG_FILE!" 2>&1

if not exist "!CDI_DIR!\!CDI_EXE!" (
    color 0E
    echo [AVISO] Extracao falhou ou executavel nao encontrado.
    call :Log "[AVISO] Extracao do CrystalDiskInfo falhou."
    color 0A
    goto FimDiskHealth
)
call :Log "CrystalDiskInfo extraido com sucesso."

:ExecutarCDI
echo.
echo Executando CrystalDiskInfo (gerando relatorio)...
echo.

pushd "!CDI_DIR!"
start /wait "" "!CDI_EXE!" /CopyExit
popd

set "CDI_TXT=!CDI_DIR!\DiskInfo.txt"
if exist "!CDI_TXT!" (
    call :Log "Relatorio CrystalDiskInfo gerado: !CDI_TXT!"
    echo.
    echo ============================================================
    echo   RELATORIO DE SAUDE DO DISCO (CrystalDiskInfo)
    echo ============================================================
    findstr /i /c:"Health Status" /c:"Temperature" /c:"Model" /c:"Firmware" /c:"Serial Number" "!CDI_TXT!"
    echo ============================================================
    echo Relatorio completo em: !CDI_TXT!
    echo (Tambem anexado ao log principal)
    echo. >> "!LOG_FILE!"
    echo --- RELATORIO CRYSTALDISKINFO --- >> "!LOG_FILE!"
    type "!CDI_TXT!" >> "!LOG_FILE!"
    echo --- FIM DO RELATORIO --- >> "!LOG_FILE!"
) else (
    color 0E
    echo [AVISO] Relatorio nao foi gerado. O disco pode nao suportar SMART
    echo         ou o WinPE carece de drivers.
    call :Log "[AVISO] DiskInfo.txt nao encontrado apos execucao."
    color 0A
)

:FimDiskHealth
echo.
echo ============================================================
echo   Verificacao de saude concluida.
echo ============================================================
pause
goto MenuPrincipal

:: ============================================================
:: FIM
:: ============================================================
:Fim
call :Log "Script encerrado pelo usuario."
echo.
echo ============================================================
echo   Obrigado por usar a Ferramenta de Reparo do Windows.
echo ============================================================
echo.
echo Log salvo em: !LOG_FILE!
echo.
pause
endlocal
exit /b 0