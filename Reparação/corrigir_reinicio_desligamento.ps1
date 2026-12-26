# Correcao de reinicio lento. Executar como Administrador.
# Para reverter: acrescentar -Desfazer
param([switch]$Desfazer)

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) { Write-Warning "Abra o PowerShell como Administrador."; return }

$au  = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU'
$do  = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization'
$drv = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\DriverSearching'
$svc = 'HKLM:\SYSTEM\CurrentControlSet\Services'
$bkp = "$env:ProgramData\correcao_reinicio_backup.json"
$tarefa = 'AtualizarDefender'

function Gravar($chave, $nome, $valor) {
    if (-not (Test-Path $chave)) { New-Item $chave -Force | Out-Null }
    if ($null -eq $valor) { Remove-ItemProperty $chave $nome -ErrorAction SilentlyContinue }
    else { Set-ItemProperty $chave $nome $valor -Type DWord }
}
function Ler($chave, $nome) { (Get-ItemProperty $chave -ErrorAction SilentlyContinue).$nome }

if ($Desfazer) {
    if (-not (Test-Path $bkp)) { Write-Warning "Backup nao encontrado."; return }
    $b = Get-Content $bkp -Raw | ConvertFrom-Json
    Gravar $au 'NoAutoUpdate' $b.NoAutoUpdate
    Gravar $do 'DODownloadMode' $b.DOMode
    Gravar $drv 'SearchOrderConfig' $b.Drivers
    Gravar "$svc\DoSvc" 'Start' $b.DoSvc
    Gravar "$svc\MapsBroker" 'Start' $b.Maps
    Gravar "$svc\wuauserv" 'Start' $b.Wua
    schtasks /Delete /TN $tarefa /F | Out-Null
    Write-Host "Configuracoes restauradas. Reinicie o computador."
    return
}

# 1. Backup (nao sobrescreve o original)
if (-not (Test-Path $bkp)) {
    @{ NoAutoUpdate = Ler $au 'NoAutoUpdate'; DOMode = Ler $do 'DODownloadMode'
       Drivers = Ler $drv 'SearchOrderConfig'; DoSvc = Ler "$svc\DoSvc" 'Start'
       Maps = Ler "$svc\MapsBroker" 'Start'; Wua = Ler "$svc\wuauserv" 'Start'
    } | ConvertTo-Json | Set-Content $bkp
}

$antes = (Get-PSDrive C).Free

# 2. Desliga atualizacoes automaticas; servico fica Manual para buscar drivers
Gravar $au 'NoAutoUpdate' 1
Gravar $drv 'SearchOrderConfig' 1
Set-Service wuauserv -StartupType Manual
Stop-Service wuauserv -Force -ErrorAction SilentlyContinue

# 3. Otimizacao de Entrega e Mapas
Gravar $do 'DODownloadMode' 100
Gravar "$svc\DoSvc" 'Start' 4
Gravar "$svc\MapsBroker" 'Start' 4

# 4. Liberar espaco (nao mexe em documentos)
Stop-Service bits -Force -ErrorAction SilentlyContinue
Remove-Item "$env:SystemRoot\SoftwareDistribution\Download\*" -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item "$env:TEMP\*", "$env:SystemRoot\Temp\*" -Recurse -Force -ErrorAction SilentlyContinue
Write-Host "Limpando componentes antigos (pode demorar bastante)..."
Dism.exe /Online /Cleanup-Image /StartComponentCleanup

# 5. Mantem as definicoes do antivirus atualizadas
$mp = "`"$env:ProgramFiles\Windows Defender\MpCmdRun.exe`" -SignatureUpdate -MMPC"
schtasks /Create /TN $tarefa /TR $mp /SC DAILY /ST 12:00 /RU SYSTEM /F | Out-Null

$ganho = [math]::Round(((Get-PSDrive C).Free - $antes) / 1GB, 1)
Write-Host "Concluido. Espaco liberado: $ganho GB. Reinicie o computador."
