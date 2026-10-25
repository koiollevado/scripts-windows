# ============================================
# ATUALIZADOR + REMOVEDOR DE VERSÕES ANTIGAS
# PowerShell 7+ (com suporte a 32 e 64 bits)
# ============================================

$ErrorActionPreference = "Stop"

# Corrige acentuação no console
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8
chcp 65001 > $null


# --------------------------------------------
# FUNÇÃO: Verificar admin
# --------------------------------------------
function Test-Admin {
    $currentUser = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal   = New-Object Security.Principal.WindowsPrincipal($currentUser)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# --------------------------------------------
# FUNÇÃO: Testar se o download é possível
# --------------------------------------------
function Test-DownloadPossible {
    param([string]$Url)

    try {
        $head = Invoke-WebRequest -Uri $Url -Method Head -UseBasicParsing -TimeoutSec 20
        return ($head.StatusCode -eq 200)
    }
    catch {
        return $false
    }
}

# --------------------------------------------
# ELEVAÇÃO
# --------------------------------------------
if (-not (Test-Admin)) {
    Write-Host "Reabrindo como administrador..." -ForegroundColor Yellow
    Start-Process powershell.exe -ArgumentList "-ExecutionPolicy Bypass -File `"$PSCommandPath`"" -Verb RunAs
    exit
}

Write-Host "Executando como administrador.`n" -ForegroundColor Green

# --------------------------------------------
# DETECTAR ARQUITETURA DO WINDOWS
# --------------------------------------------
$is64Bit = [Environment]::Is64BitOperatingSystem

if ($is64Bit) {
    Write-Host "Sistema detectado: Windows 64 bits" -ForegroundColor Cyan
    $targetArch = "x64"
    $msiPattern = "*win-x64.msi"
}
else {
    Write-Host "Sistema detectado: Windows 32 bits" -ForegroundColor Cyan
    $targetArch = "x86"
    $msiPattern = "*win-x86.msi"
}

# --------------------------------------------
# OBTER A VERSÃO CORRETA CONFORME A ARQUITETURA
# --------------------------------------------
try {
    if ($is64Bit) {
        Write-Host "Consultando a versão mais recente (64 bits)..." -ForegroundColor Cyan
        $response = Invoke-RestMethod -Uri "https://api.github.com/repos/PowerShell/PowerShell/releases/latest" `
                                      -Headers @{ "User-Agent" = "PowerShell-Updater" }
        
        $latestVersion = ($response.tag_name -replace "^v", "").Trim()
        $asset = $response.assets | Where-Object { $_.name -like $msiPattern } | Select-Object -First 1
    }
    else {
        Write-Host "Procurando a versão mais recente compatível com 32 bits..." -ForegroundColor Cyan
        
        $releases = Invoke-RestMethod -Uri "https://api.github.com/repos/PowerShell/PowerShell/releases?per_page=40" `
                                      -Headers @{ "User-Agent" = "PowerShell-Updater" }
        
        $found = $false
        foreach ($release in $releases) {
            $asset = $release.assets | Where-Object { $_.name -like $msiPattern } | Select-Object -First 1
            if ($asset) {
                $response = $release
                $latestVersion = ($release.tag_name -replace "^v", "").Trim()
                $found = $true
                break
            }
        }

        if (-not $found) {
            Write-Host "`nNenhum instalador 32 bits encontrado nas releases recentes." -ForegroundColor Red
            Write-Host "A Microsoft descontinuou o suporte a PowerShell 32 bits." -ForegroundColor Yellow
            Pause
            exit 1
        }
    }

    Write-Host "Versão selecionada: $latestVersion ($targetArch)" -ForegroundColor Green
}
catch {
    Write-Host "ERRO: Não foi possível consultar as releases no GitHub." -ForegroundColor Red
    Write-Host $_.Exception.Message
    Pause
    exit 1
}

# --------------------------------------------
# LISTAR VERSÕES INSTALADAS (via Registro)
# --------------------------------------------
Write-Host "`nProcurando versões instaladas..." -ForegroundColor Cyan

$uninstallPaths = @(
    "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
    "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*"
)

$installedPackages = @()

foreach ($path in $uninstallPaths) {
    Get-ItemProperty $path -ErrorAction SilentlyContinue | Where-Object {
        $_.DisplayName -like "PowerShell*" -and
        $_.DisplayName -notlike "*Windows PowerShell*" -and
        $_.DisplayName -notlike "*Preview*"
    } | ForEach-Object {
        $installedPackages += [PSCustomObject]@{
            Name            = $_.DisplayName
            Version         = $_.DisplayVersion
            UninstallString = $_.UninstallString
            QuietUninstall  = $_.QuietUninstallString
            ProductCode     = $_.PSChildName
        }
    }
}

if (-not $installedPackages) {
    Write-Host "Nenhuma versão PowerShell 7+ encontrada." -ForegroundColor Yellow
}

# --------------------------------------------
# VERIFICAR SE PRECISA INSTALAR
# --------------------------------------------
$needsInstall = $true

foreach ($pkg in $installedPackages) {
    try {
        if ([version]$pkg.Version -eq [version]$latestVersion) {
            $needsInstall = $false
            break
        }
    }
    catch { }
}

# Verifica também o pwsh em execução
try {
    $currentPwsh = Get-Command pwsh -ErrorAction SilentlyContinue
    if ($currentPwsh) {
        $runningVersion = & $currentPwsh.Source -NoProfile -Command '$PSVersionTable.PSVersion.ToString()'
        if ([version]$runningVersion -eq [version]$latestVersion) {
            $needsInstall = $false
        }
    }
}
catch { }

# --------------------------------------------
# SE PRECISAR INSTALAR → CONFIRMAR DOWNLOAD ANTES DE DESINSTALAR
# --------------------------------------------
if ($needsInstall) {

    if (-not $asset -or -not $asset.browser_download_url) {
        Write-Host "`nERRO: Instalador $msiPattern não encontrado na release." -ForegroundColor Red
        Write-Host "Nenhuma alteração será feita no sistema." -ForegroundColor Yellow
        Pause
        exit 1
    }

    $downloadUrl = $asset.browser_download_url
    Write-Host "`nVerificando se o download é possível..." -ForegroundColor Cyan

    if (-not (Test-DownloadPossible -Url $downloadUrl)) {
        Write-Host "ERRO: Não foi possível acessar o arquivo de instalação." -ForegroundColor Red
        Write-Host "Possíveis causas: falta de internet, bloqueio de firewall ou URL indisponível." -ForegroundColor Yellow
        Write-Host "Nenhuma versão antiga será desinstalada." -ForegroundColor Yellow
        Pause
        exit 1
    }

    Write-Host "Download confirmado como possível." -ForegroundColor Green

    # --------------------------------------------
    # REMOVER VERSÕES ANTIGAS (só chega aqui se o download for possível)
    # --------------------------------------------
    Write-Host "`nIniciando remoção de versões antigas..." -ForegroundColor Cyan

    foreach ($pkg in $installedPackages) {
        $name    = $pkg.Name
        $version = $pkg.Version

        Write-Host "`nEncontrado: $name ($version)" -ForegroundColor White

        try {
            $currentVer = [version]$version
            $targetVer  = [version]$latestVersion

            if ($currentVer -lt $targetVer) {
                Write-Host "Removendo versão antiga..." -ForegroundColor Yellow

                if ($pkg.QuietUninstall) {
                    $cmd = $pkg.QuietUninstall
                }
                elseif ($pkg.UninstallString -match "msiexec") {
                    $cmd = "msiexec.exe /x $($pkg.ProductCode) /qn /norestart"
                }
                else {
                    $cmd = $pkg.UninstallString
                }

                Start-Process -FilePath "cmd.exe" -ArgumentList "/c $cmd" -Wait -NoNewWindow
                Write-Host "Removido com sucesso." -ForegroundColor Green
            }
            else {
                Write-Host "Mantendo versão atual (igual ou mais recente)." -ForegroundColor Green
            }
        }
        catch {
            Write-Host "Falha ao processar $name : $($_.Exception.Message)" -ForegroundColor Red
        }
    }

    # --------------------------------------------
    # DOWNLOAD + INSTALAÇÃO
    # --------------------------------------------
    Write-Host "`nBaixando versão $latestVersion ($targetArch)..." -ForegroundColor Cyan

    $file = Join-Path $env:TEMP "powershell-latest.msi"

    try {
        if (Test-Path $file) { Remove-Item $file -Force }

        # Garante barra de progresso no download
        $oldProgressPreference = $ProgressPreference
        $ProgressPreference = 'Continue'

        Invoke-WebRequest -Uri $downloadUrl -OutFile $file -UseBasicParsing

        $ProgressPreference = $oldProgressPreference

        if (-not (Test-Path $file) -or (Get-Item $file).Length -lt 1MB) {
            throw "Download incompleto ou arquivo inválido."
        }

        Write-Host "`nInstalando (barra de progresso será exibida)..." -ForegroundColor Cyan
        
        # /passive = mostra barra de progresso
        $process = Start-Process msiexec.exe -ArgumentList "/i `"$file`" /passive /norestart" -Wait -PassThru

        if ($process.ExitCode -eq 0 -or $process.ExitCode -eq 3010) {
            Write-Host "Instalação concluída com sucesso." -ForegroundColor Green
        }
        else {
            Write-Host "Instalação finalizou com código: $($process.ExitCode)" -ForegroundColor Yellow
        }
    }
    catch {
        Write-Host "ERRO durante download/instalação: $($_.Exception.Message)" -ForegroundColor Red
    }
    finally {
        if (Test-Path $file) {
            Remove-Item $file -Force -ErrorAction SilentlyContinue
        }
    }
}
else {
    Write-Host "`nJá está na versão mais recente disponível para este sistema ($latestVersion)." -ForegroundColor Green
}

# --------------------------------------------
# NOTIFICAÇÃO ESPECIAL PARA 32 BITS
# --------------------------------------------
if (-not $is64Bit) {
    Write-Host "`n============================================================" -ForegroundColor Yellow
    Write-Host " AVISO IMPORTANTE - SISTEMA 32 BITS" -ForegroundColor Yellow
    Write-Host "============================================================" -ForegroundColor Yellow
    Write-Host "A versão $latestVersion é a mais atualizada disponível" -ForegroundColor White
    Write-Host "que ainda possui instalador compatível com Windows 32 bits." -ForegroundColor White
    Write-Host ""
    Write-Host "A Microsoft descontinuou o suporte oficial ao PowerShell" -ForegroundColor White
    Write-Host "para sistemas 32 bits. Não haverá novas atualizações" -ForegroundColor White
    Write-Host "oficiais para esta arquitetura." -ForegroundColor White
    Write-Host "============================================================" -ForegroundColor Yellow
}

Write-Host "`nProcesso finalizado." -ForegroundColor Cyan
Pause