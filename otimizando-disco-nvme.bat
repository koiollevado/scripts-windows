 
@echo off
cls
setlocal EnableExtensions EnableDelayedExpansion

:: ============================================================
:: VERIFICAR PRIVILEGIOS DE ADMINISTRADOR
:: ============================================================
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo.
    echo ============================================================
    echo  ERRO: ESTE SCRIPT DEVE SER EXECUTADO COMO ADMINISTRADOR
    echo ============================================================
    echo.
    pause
    exit /b
)

:: ============================================================
:: DEFINICAO DA CHAVE
:: ============================================================
set "REG_KEY=HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Policies\Microsoft\FeatureManagement\Overrides"
set "REG_VALUE=1176759950"
set "REG_TYPE=REG_DWORD"

:: ============================================================
:: MENU PRINCIPAL
:: ============================================================
:MENU
cls
echo ============================================================
echo   GERENCIAR FEATURE MANAGEMENT - OVERRIDE 1176759950
echo ============================================================
echo.
echo [1] Aplicar chave de registro (ativar)
echo [2] Remover chave de registro (desativar)
echo [0] Sair
echo.
set /p OPCAO=Escolha uma opcao: 

if "%OPCAO%"=="1" goto APLICAR
if "%OPCAO%"=="2" goto REMOVER
if "%OPCAO%"=="0" goto FIM

echo.
echo Opcao invalida.
pause
goto MENU

:: ============================================================
:: APLICAR CHAVE
:: ============================================================
:APLICAR
cls
echo Aplicando chave de registro...
echo.

reg add "%REG_KEY%" ^
    /v "%REG_VALUE%" ^
    /t %REG_TYPE% ^
    /d 1 ^
    /f >nul 2>&1

if %errorlevel% equ 0 (
    echo Chave aplicada com sucesso.
) else (
    echo ERRO ao aplicar a chave de registro.
)

echo.
pause
goto MENU

:: ============================================================
:: REMOVER CHAVE
:: ============================================================
:REMOVER
cls
echo Removendo chave de registro...
echo.

reg delete "%REG_KEY%" ^
    /v "%REG_VALUE%" ^
    /f >nul 2>&1

if %errorlevel% equ 0 (
    echo Chave removida com sucesso.
) else (
    echo A chave nao existe ou ocorreu um erro.
)

echo.
pause
goto MENU

:: ============================================================
:: ENCERRAMENTO
:: ============================================================
:FIM
echo.
echo Operacao finalizada.
endlocal
exit /b
