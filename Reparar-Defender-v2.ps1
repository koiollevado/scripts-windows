# Reparar-Defender-v2.ps1
# Windows 10 Enterprise 2016 LTSB x64 (1607) - PowerShell 5.1
# Uso (PowerShell como Administrador):
#   powershell -ExecutionPolicy Bypass -File .\Reparar-Defender-v2.ps1 -SomenteDiagnostico
#   powershell -ExecutionPolicy Bypass -File .\Reparar-Defender-v2.ps1
# (Texto sem acentos de proposito, para evitar erro de codificacao.)

#Requires -Version 5.0
[CmdletBinding()]
param(
    [switch]$SomenteDiagnostico
)

function Info($t)  { Write-Host "`n== $t ==" -ForegroundColor Cyan }
function Ok($t)    { Write-Host "[OK]    $t" -ForegroundColor Green }
function Aviso($t) { Write-Host "[AVISO] $t" -ForegroundColor Yellow }
function Erro($t)  { Write-Host "[ERRO]  $t" -ForegroundColor Red }

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) { Erro "Execute o PowerShell como Administrador."; exit 1 }
if (-not [Environment]::Is64BitProcess) { Erro "Use o PowerShell de 64 bits."; exit 1 }

$pasta = Join-Path $env:SystemDrive "ReparoDefender"
New-Item -ItemType Directory -Path $pasta -Force | Out-Null
$carimbo = Get-Date -Format "yyyyMMdd_HHmmss"
Start-Transcript -Path (Join-Path $pasta "log_$carimbo.txt") | Out-Null

function Get-MpCmd {
    $plat = Join-Path $env:ProgramData "Microsoft\Windows Defender\Platform"
    if (Test-Path $plat) {
        $exe = Get-ChildItem $plat -Directory | Sort-Object Name -Descending |
            ForEach-Object { Join-Path $_.FullName "MpCmdRun.exe" } |
            Where-Object { Test-Path $_ } | Select-Object -First 1
        if ($exe) { return $exe }
    }
    return (Join-Path $env:ProgramFiles "Windows Defender\MpCmdRun.exe")
}

function Update-Assinaturas {
    foreach ($fonte in @($null, "MicrosoftUpdateServer", "MMPC")) {
        try {
            if ($fonte) { Update-MpSignature -UpdateSource $fonte -ErrorAction Stop }
            else { Update-MpSignature -ErrorAction Stop }
            Ok "Assinaturas atualizadas."
            return $true
        } catch { Aviso "Falha na atualizacao ($fonte): $($_.Exception.Message)" }
    }
    return $false
}

# ---------- VERIFICACAO ----------
function Get-Estado {
    $prot = $false; $ass = $false; $det = "Defender nao responde"
    try {
        $s = Get-MpComputerStatus -ErrorAction Stop
        $srv = (Get-Service WinDefend -ErrorAction Stop).Status -eq "Running"
        $prot = [bool]($srv -and $s.AMServiceEnabled -and $s.AntivirusEnabled -and $s.RealTimeProtectionEnabled)
        if ($s.AntivirusSignatureLastUpdated) {
            $ass = ((Get-Date) - $s.AntivirusSignatureLastUpdated).TotalDays -le 3
        }
        $det = "Servico=$srv Antivirus=$($s.AntivirusEnabled) TempoReal=$($s.RealTimeProtectionEnabled) Definicoes=$($s.AntivirusSignatureLastUpdated)"
    } catch { }
    [pscustomobject]@{ Protecao = $prot; Assinaturas = $ass; OK = ($prot -and $ass); Detalhe = $det }
}

function Test-Defender($momento, [int]$tentativas = 1) {
    for ($i = 1; $i -le $tentativas; $i++) {
        $e = Get-Estado
        if ($e.OK -or $i -eq $tentativas) { break }
        Start-Sleep -Seconds 5
    }
    $msg = "Verificacao ($momento): $($e.Detalhe)"
    if ($e.OK) { Ok $msg } else { Aviso $msg }
    return $e
}

function Enable-Defender {
    foreach ($svc in "WinDefend", "WdNisSvc") { Start-Service $svc -ErrorAction SilentlyContinue }
    try {
        Set-MpPreference -DisableRealtimeMonitoring $false -DisableBehaviorMonitoring $false -DisableIOAVProtection $false -ErrorAction Stop
    } catch { Aviso "Nao foi possivel reativar a protecao: $($_.Exception.Message)" }
}

# ---------- DIAGNOSTICO ----------
Info "Estado atual"
Test-Defender "Inicial" | Out-Null
$os = Get-CimInstance Win32_OperatingSystem
Write-Host "Sistema: $($os.Caption) build $($os.BuildNumber)"
Write-Host "Data/hora: $(Get-Date)"
Write-Host ("Espaco livre: {0:N1} GB" -f ((Get-PSDrive $env:SystemDrive[0]).Free / 1GB))

Info "Outros antivirus"
$outros = @(Get-CimInstance -Namespace root\SecurityCenter2 -ClassName AntiVirusProduct -ErrorAction SilentlyContinue |
    Where-Object { $_.displayName -notmatch "Defender" })
if ($outros.Count -gt 0) {
    Aviso "Detectado: $(($outros.displayName) -join ', ')"
    Aviso "Desinstale-o (com a ferramenta do fabricante), reinicie e rode o script de novo."
    if (-not $SomenteDiagnostico) { Stop-Transcript | Out-Null; exit 2 }
} else { Ok "Nenhum outro antivirus registrado." }

Info "Politicas, proxy e servicos"
$base = "HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender"
$politicas = @{
    $base = @("DisableAntiSpyware", "DisableAntiVirus")
    "$base\Real-Time Protection" = @("DisableRealtimeMonitoring", "DisableBehaviorMonitoring",
        "DisableOnAccessProtection", "DisableScanOnRealtimeEnable", "DisableIOAVProtection")
}
foreach ($chave in $politicas.Keys) {
    foreach ($nome in $politicas[$chave]) {
        $v = (Get-ItemProperty -Path $chave -Name $nome -ErrorAction SilentlyContinue).$nome
        if ($v -eq 1) { Aviso "Politica bloqueando: $nome" }
    }
}
if ((Get-CimInstance Win32_ComputerSystem).PartOfDomain) {
    Aviso "Computador em dominio: uma GPO pode reaplicar bloqueios. Fale com o administrador."
}
$wu = Get-ItemProperty "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate" -ErrorAction SilentlyContinue
if ($wu.WUServer) { Aviso "WSUS configurado: $($wu.WUServer)" }
netsh winhttp show proxy
Get-Service WinDefend, WdNisSvc, wuauserv, BITS, CryptSvc, wscsvc -ErrorAction SilentlyContinue |
    Format-Table Name, Status, StartType -AutoSize | Out-Host

$ifeo = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options"
$sequestros = @("MsMpEng.exe", "MpCmdRun.exe", "NisSrv.exe", "MSASCui.exe", "MSASCuiL.exe") |
    Where-Object { (Get-ItemProperty "$ifeo\$_" -ErrorAction SilentlyContinue).Debugger }
if ($sequestros) { Erro "Possivel MALWARE bloqueando: $($sequestros -join ', ')" }

if ($SomenteDiagnostico) { Stop-Transcript | Out-Null; exit 0 }

# ---------- ETAPAS (da mais simples a mais complexa) ----------
# Tipo: Protecao = so roda se a protecao falhar; Assinatura = so se as definicoes
# estiverem antigas; Ambos = roda se qualquer um dos dois falhar.
$etapas = @(
    @{ Nome = "Sincronizar data e hora"; Tipo = "Ambos"; Acao = {
        Start-Service w32time -ErrorAction SilentlyContinue
        w32tm /resync
    } }
    @{ Nome = "Reativar protecao em tempo real"; Tipo = "Protecao"; Acao = {
        Enable-Defender
    } }
    @{ Nome = "Atualizar definicoes"; Tipo = "Assinatura"; Acao = {
        Update-Assinaturas | Out-Null
    } }
    @{ Nome = "Corrigir servicos"; Tipo = "Ambos"; Acao = {
        $inicio = @{ WdBoot = 0; WdFilter = 0; WdNisDrv = 3; WinDefend = 2; WdNisSvc = 3 }
        foreach ($svc in $inicio.Keys) {
            $k = "HKLM:\SYSTEM\CurrentControlSet\Services\$svc"
            if (-not (Test-Path $k)) { Erro "$svc ausente."; continue }
            if ((Get-ItemProperty $k).Start -ne $inicio[$svc]) {
                try { Set-ItemProperty $k -Name Start -Value $inicio[$svc] -ErrorAction Stop; Ok "$svc corrigido (reinicie)." }
                catch { Aviso "$svc protegido; corrija pelo Modo de Seguranca." }
            }
        }
        foreach ($svc in "BITS", "wuauserv") { Set-Service $svc -StartupType Manual -ErrorAction SilentlyContinue }
        Set-Service CryptSvc -StartupType Automatic -ErrorAction SilentlyContinue
        foreach ($svc in "CryptSvc", "BITS", "wuauserv", "wscsvc") { Start-Service $svc -ErrorAction SilentlyContinue }
        Update-Assinaturas | Out-Null
    } }
    @{ Nome = "Remover bloqueios (politicas e registro)"; Tipo = "Ambos"; Acao = {
        if (Test-Path $base) {
            reg export "HKLM\SOFTWARE\Policies\Microsoft\Windows Defender" "$pasta\politicas_$carimbo.reg" /y | Out-Null
        }
        foreach ($chave in $politicas.Keys) {
            foreach ($nome in $politicas[$chave]) {
                Remove-ItemProperty -Path $chave -Name $nome -ErrorAction SilentlyContinue
            }
        }
        foreach ($exe in $sequestros) { Remove-ItemProperty "$ifeo\$exe" -Name Debugger -ErrorAction SilentlyContinue }
        Update-Assinaturas | Out-Null
    } }
    @{ Nome = "Limpar cache de definicoes"; Tipo = "Ambos"; Acao = {
        $mp = Get-MpCmd
        if (Test-Path $mp) { & $mp -RemoveDefinitions -All; & $mp -SignatureUpdate }
        Update-Assinaturas | Out-Null
    } }
    @{ Nome = "Instalar pacote manual (mpam-fe.exe)"; Tipo = "Ambos"; Acao = {
        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
            $pacote = Join-Path $pasta "mpam-fe.exe"
            Invoke-WebRequest "https://go.microsoft.com/fwlink/?LinkID=121721&arch=x64" -OutFile $pacote -UseBasicParsing -ErrorAction Stop
            $ass = Get-AuthenticodeSignature $pacote
            if ($ass.Status -ne "Valid" -or $ass.SignerCertificate.Subject -notmatch "O=Microsoft Corporation") {
                throw "Assinatura digital invalida."
            }
            $p = Start-Process $pacote -Wait -PassThru
            if ($p.ExitCode -eq 0) { Ok "Pacote instalado." } else { Erro "Codigo de saida: $($p.ExitCode)" }
        } catch { Erro "Falha no pacote manual: $($_.Exception.Message)" }
    } }
    @{ Nome = "Redefinir Windows Update"; Tipo = "Ambos"; Acao = {
        Stop-Service wuauserv, BITS, CryptSvc -Force -ErrorAction SilentlyContinue
        Rename-Item "$env:SystemRoot\SoftwareDistribution" "SoftwareDistribution.old_$carimbo" -ErrorAction SilentlyContinue
        Rename-Item "$env:SystemRoot\System32\catroot2" "catroot2.old_$carimbo" -ErrorAction SilentlyContinue
        Start-Service CryptSvc, BITS, wuauserv -ErrorAction SilentlyContinue
        Update-Assinaturas | Out-Null
    } }
    @{ Nome = "Reparar imagem do Windows (DISM)"; Tipo = "Ambos"; Acao = {
        DISM.exe /Online /Cleanup-Image /RestoreHealth
        Update-Assinaturas | Out-Null
    } }
    @{ Nome = "Verificar arquivos do sistema (SFC)"; Tipo = "Ambos"; Acao = {
        sfc.exe /scannow
        Update-Assinaturas | Out-Null
    } }
)

$resumo = @()
$restauracao = $false
$n = 0
foreach ($etapa in $etapas) {
    $n++
    Info "Etapa $n de $($etapas.Count): $($etapa.Nome)"
    $antes = Test-Defender "antes"
    if ($antes.OK) { Ok "Defender funcionando. Nao ha mais etapas a executar."; break }
    if (($etapa.Tipo -eq "Protecao" -and $antes.Protecao) -or ($etapa.Tipo -eq "Assinatura" -and $antes.Assinaturas)) {
        Write-Host "Etapa nao necessaria, pulando."
        continue
    }
    if (-not $restauracao) {
        $restauracao = $true
        try { Checkpoint-Computer -Description "Antes do reparo do Defender" -RestorePointType MODIFY_SETTINGS -ErrorAction Stop; Ok "Ponto de restauracao criado." }
        catch { Aviso "Ponto de restauracao nao criado: $($_.Exception.Message)" }
    }
    try {
        & $etapa.Acao | Out-Host
        if (-not (Get-Estado).Protecao) { Enable-Defender }
    } catch { Erro "Falha na etapa: $($_.Exception.Message)" }
    $depois = Test-Defender "depois" 6
    $resumo += [pscustomobject]@{ Etapa = $etapa.Nome; TempoReal = $depois.Protecao; Definicoes = $depois.Assinaturas }
    if ($depois.OK) { Ok "Problema resolvido na etapa: $($etapa.Nome)"; break }
}

# ---------- RESULTADO ----------
Info "Resultado final"
if ($resumo) { $resumo | Format-Table -AutoSize -Wrap | Out-Host }
$final = Test-Defender "final"
if ($final.OK) {
    try { Start-MpScan -ScanType QuickScan -ErrorAction Stop; Ok "Verificacao rapida concluida." }
    catch { Aviso "Verificacao nao executada: $($_.Exception.Message)" }
    $codigo = 0
} else {
    Erro "Nao resolvido. 1) Reinicie e rode o script de novo."
    Erro "2) Suspeita de malware: salve seus arquivos e execute Start-MpWDOScan (reinicia o PC)."
    Erro "3) Se persistir: reparo com a ISO ou reinstalacao em uma versao com suporte."
    $codigo = 3
}
Write-Host "Log salvo em $pasta"
Stop-Transcript | Out-Null
exit $codigo
