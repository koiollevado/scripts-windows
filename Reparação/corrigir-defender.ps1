#Requires -Version 5.1
#Requires -RunAsAdministrator
# Alvo: Windows 10 Enterprise 2016 LTSB (1607), 64 bits
if ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess) {
    Write-Warning "Abra o PowerShell de 64 bits (não o x86) e rode de novo."
    Read-Host "Pressione Enter para sair"
    exit
}
# Rode de novo apos cada reinicializacao: ele para assim que o Defender estiver OK.
$build = [Environment]::OSVersion.Version.Build
if ($build -ne 14393) {
    Write-Warning "Script preparado para a build 14393 (LTSB 2016). Build atual: $build"
    if ((Read-Host "Continuar mesmo assim? (S/N)") -ne 'S') { exit }
}
$mp = "$env:ProgramFiles\Windows Defender\MpCmdRun.exe"
Start-Transcript "$env:PUBLIC\corrigir-defender.log" -Append

function Confirmar($pergunta) { (Read-Host "$pergunta (S/N)") -eq 'S' }

function Sair($msg, $cor = 'Green') {
    Write-Host "`n$msg" -ForegroundColor $cor
    Stop-Transcript
    Read-Host "Pressione Enter para sair"
    exit
}

function Ativo {
    try {
        $s = Get-MpComputerStatus -ErrorAction Stop
        return ($s.AMServiceEnabled -and $s.AntivirusEnabled -and $s.RealTimeProtectionEnabled -and
                $s.BehaviorMonitorEnabled -and $s.IoavProtectionEnabled)
    } catch { return $false }
}

function Atualizar {
    # 1) fonte padrão  2) servidor da Microsoft  3) instalador manual
    & $mp -SignatureUpdate | Out-Host
    if ($LASTEXITCODE -eq 0) { return $true }
    & $mp -SignatureUpdate -MMPC | Out-Host
    if ($LASTEXITCODE -eq 0) { return $true }
    return (InstalarManual)
}

function InstalarManual {
    $arq = "$env:TEMP\mpam-fe.exe"
    $local = Join-Path $PSScriptRoot "mpam-fe.exe"
    try {
        if (Test-Path $local) {
            Copy-Item $local $arq -Force -ErrorAction Stop
        } else {
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
            Invoke-WebRequest "https://go.microsoft.com/fwlink/?LinkID=121721&arch=x64" -OutFile $arq -UseBasicParsing -ErrorAction Stop
        }
        $ass = Get-AuthenticodeSignature $arq
        if ($ass.Status -ne 'Valid' -or $ass.SignerCertificate.Subject -notmatch 'O=Microsoft Corporation') {
            Write-Warning "Assinatura do instalador inválida. Não executado."
            return $false
        }
        $proc = Start-Process $arq -Wait -PassThru -ErrorAction Stop
        return ($proc.ExitCode -eq 0)
    } catch {
        Write-Warning "Instalação manual falhou: $($_.Exception.Message)"
        return $false
    }
}

function Testar($etapa) {
    Start-Service WinDefend -ErrorAction SilentlyContinue
    $ok = Atualizar
    if ($ok -and (Ativo)) { Sair "O Windows Defender está ATIVO e ATUALIZADO. ($etapa)" }
    Write-Host "Ainda há falha (ativo: $(Ativo); atualização: $ok)." -ForegroundColor Yellow
}

# 1. Verificação inicial
Testar "verificação inicial"

# 2. Outros antivírus
$outros = Get-CimInstance -Namespace root/SecurityCenter2 -ClassName AntiVirusProduct -ErrorAction SilentlyContinue |
    Where-Object displayName -notmatch 'Defender'
if ($outros) {
    Write-Warning "Antivírus encontrado: $($outros.displayName -join ', ')"
    Write-Host "Solução: desinstalar, reiniciar e rodar o script de novo."
    if (Confirmar "Abrir a tela de desinstalação?") {
        Start-Process appwiz.cpl
        Sair "Desinstale, reinicie e rode o script novamente." Yellow
    }
} else { Write-Host "Nenhum outro antivírus registrado." }

# 2b. Registro
$base = "HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender"
$rt = "$base\Real-Time Protection"
$chaves = @(
    @($base, "DisableAntiSpyware"), @($base, "DisableAntiVirus"),
    @($rt, "DisableRealtimeMonitoring"), @($rt, "DisableBehaviorMonitoring"),
    @($rt, "DisableOnAccessProtection"), @($rt, "DisableScanOnRealtimeEnable"),
    @($rt, "DisableIOAVProtection")
)
$ruins = @($chaves | Where-Object { (Get-ItemProperty $_[0] -ErrorAction SilentlyContinue).($_[1]) -eq 1 })
if (-not $ruins) {
    Write-Host "Nenhuma alteração de registro conhecida encontrada."
} else {
    Write-Warning "Registro alterado, bloqueando o Defender:"
    $ruins | ForEach-Object { Write-Host " - $($_[0])\$($_[1]) = 1" }
    if ((Get-CimInstance Win32_ComputerSystem).PartOfDomain) {
        Write-Warning "PC de domínio: peça ajuda ao suporte de TI."
    } elseif (Confirmar "Solução: fazer backup e remover essas chaves?") {
        reg export "HKLM\SOFTWARE\Policies\Microsoft\Windows Defender" "$env:PUBLIC\defender-backup-$(Get-Date -f yyyyMMddHHmmss).reg" /y | Out-Null
        if ($LASTEXITCODE -eq 0) {
            $ruins | ForEach-Object { Remove-ItemProperty $_[0] -Name $_[1] }
            Testar "registro corrigido"
            if (Confirmar "Reiniciar para aplicar a correção?") { Stop-Transcript; Restart-Computer; exit }
        } else { Write-Warning "Backup falhou; registro não alterado." }
    }
}

# 3 em diante: ordem gradual
if (Confirmar "`nApagar o banco de dados e baixar o mais recente?") {
    & $mp -RemoveDefinitions -All | Out-Host
    Testar "banco de dados reinstalado"
}

if (Confirmar "`nAtivar serviços, tarefas e proteção em tempo real?") {
    Start-Service Schedule, wscsvc, WinDefend -ErrorAction SilentlyContinue
    Get-ScheduledTask -TaskPath "\Microsoft\Windows\Windows Defender\" -ErrorAction SilentlyContinue |
        Where-Object State -eq 'Disabled' | Enable-ScheduledTask | Out-Null
    Set-MpPreference -DisableRealtimeMonitoring $false -DisableBehaviorMonitoring $false -DisableIOAVProtection $false -ErrorAction SilentlyContinue
    Testar "proteções ativadas"
}

if (Confirmar "`nRenovar o cache do Windows Update?") {
    Stop-Service wuauserv, bits -Force -ErrorAction SilentlyContinue
    Rename-Item "$env:windir\SoftwareDistribution" "SoftwareDistribution.old-$(Get-Date -f yyyyMMddHHmmss)" -ErrorAction SilentlyContinue
    Start-Service bits, wuauserv -ErrorAction SilentlyContinue
    Testar "Windows Update renovado"
}

if (Confirmar "`nReparar o Windows com DISM e SFC (demorado)?") {
    DISM /Online /Cleanup-Image /RestoreHealth | Out-Host
    sfc /scannow | Out-Host
    Testar "Windows reparado"
}

if (Confirmar "`nFazer a verificação offline? O PC reinicia NA HORA") {
    reagentc /enable | Out-Null
    if ((Get-BitLockerVolume $env:SystemDrive -ErrorAction SilentlyContinue).ProtectionStatus -eq 'On') {
        Suspend-BitLocker $env:SystemDrive -RebootCount 2 | Out-Null
    }
    try {
        Start-MpWDOScan -ErrorAction Stop
        Sair "Após reiniciar, rode o script novamente." Yellow
    } catch { Write-Warning "A verificação offline falhou." }
}

Sair "Não resolvido. Use o Microsoft Safety Scanner; se persistir, faça o reparo do Windows mantendo os arquivos." Red
