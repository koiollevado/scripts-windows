@echo off
setlocal

set "DESTINO=C:\Scripts"
set "ICONE=%DESTINO%\power-button.ico"
set "NOME_ATALHO=Desligar Reiniciar Windows"

rem Cria a pasta de destino, se ainda nao existir
if not exist "%DESTINO%\" mkdir "%DESTINO%"
if not exist "%DESTINO%\" goto :erro_pasta

rem Copia o script e o icone, se estiverem sendo executados de outra pasta
if /i "%~dp0"=="%DESTINO%\" goto :verifica_icone
copy /y "%~f0" "%DESTINO%\" >nul || goto :erro_copia
if exist "%~dp0power-button.ico" copy /y "%~dp0power-button.ico" "%ICONE%" >nul

:verifica_icone
if not exist "%ICONE%" goto :erro_icone

rem Cria o atalho na Area de Trabalho, mesmo que ela esteja no OneDrive
powershell -NoProfile -Command ^
  "$ErrorActionPreference = 'Stop';" ^
  "$desktop = [Environment]::GetFolderPath('Desktop');" ^
  "$shell = New-Object -ComObject WScript.Shell;" ^
  "$atalho = $shell.CreateShortcut((Join-Path $desktop ($env:NOME_ATALHO + '.lnk')));" ^
  "$atalho.TargetPath = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe';" ^
  "$atalho.Arguments = '-NoProfile -WindowStyle Hidden -Command (New-Object -ComObject Shell.Application).ShutdownWindows()';" ^
  "$atalho.WindowStyle = 7;" ^
  "$atalho.IconLocation = $env:ICONE + ',0';" ^
  "$atalho.Save()"
if errorlevel 1 goto :erro_atalho

echo.
echo Atalho criado com sucesso. Arquivos em %DESTINO%
pause
exit /b 0

:erro_pasta
echo ERRO: nao foi possivel criar %DESTINO%. Tente executar como administrador.
goto :fim_erro

:erro_copia
echo ERRO: nao foi possivel copiar o script para %DESTINO%.
goto :fim_erro

:erro_icone
echo ERRO: power-button.ico nao encontrado. Coloque-o na mesma pasta deste script.
goto :fim_erro

:erro_atalho
echo ERRO: nao foi possivel criar o atalho.

:fim_erro
pause
exit /b 1
