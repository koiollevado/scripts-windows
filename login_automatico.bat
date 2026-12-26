@echo off
setlocal

rem --- Pede permissao de administrador ---
net session >nul 2>&1
if errorlevel 1 (
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

rem --- Nao altera computador de empresa ou escola em dominio ---
powershell -NoProfile -Command "if ((Get-CimInstance Win32_ComputerSystem).PartOfDomain) { exit 1 }"
if errorlevel 1 (
    echo Este computador esta em um dominio. Fale com o suporte de TI.
    pause
    exit /b
)

echo Usuarios deste computador:
net user
set "U=%USERNAME%"
set /p "U=Nome do usuario [Enter = %USERNAME%]: "

net user "%U%" >nul 2>&1
if errorlevel 1 (
    echo Usuario nao encontrado.
    pause
    exit /b
)

rem --- Remove a troca obrigatoria e a expiracao da senha ---
net user "%U%" /logonpasswordchg:no
powershell -NoProfile -Command "Set-LocalUser -Name $env:U -PasswordNeverExpires $true"
if errorlevel 1 echo AVISO: nao foi possivel desativar a expiracao. Anote a mensagem acima.

rem --- Baixa a ferramenta oficial Autologon, da Microsoft ---
echo Baixando o Autologon...
powershell -NoProfile -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; Invoke-WebRequest -UseBasicParsing 'https://live.sysinternals.com/Autologon.exe' -OutFile \"$env:TEMP\Autologon.exe\""
if errorlevel 1 (
    echo Falha no download. Verifique a internet.
    pause
    exit /b
)

echo.
echo Na janela que abrir: confira o usuario %U%, digite a senha ATUAL e clique em Enable.
start /wait "" "%TEMP%\Autologon.exe"

echo.
echo Pronto. Reinicie o computador para testar.
pause
