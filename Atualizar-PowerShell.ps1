# ============================================
# ATUALIZADOR DO POWERSHELL 7+ (x64 / x86 / ARM64)
# Compatível com Windows PowerShell 2.0, 3.0, 4.0 e 5.x
# Salvar como UTF-8 com BOM
# ============================================
# Obs.: não usar #Requires, [PSCustomObject], Invoke-RestMethod,
# Invoke-WebRequest, ConvertFrom-Json direto, Get-FileHash, $PSCommandPath,
# operador -in nem Where-Object com sintaxe simplificada: nada disso existe no PS 2.0.

$ErrorActionPreference = "Stop"

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8
chcp 65001 > $null

Write-Host "PowerShell em uso: $($PSVersionTable.PSVersion)" -ForegroundColor DarkGray

# TLS 1.2 (valor 3072) é obrigatório para falar com o GitHub.
# O valor numérico é usado porque [Net.SecurityProtocolType]::Tls12 não existe em .NET antigo.
try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072
}
catch {
    Write-Host "AVISO: não foi possível habilitar TLS 1.2 (falta .NET 4.5+ ou a atualização KB3140245)." -ForegroundColor Yellow
}

# Usa o proxy do sistema com as credenciais do usuário (redes corporativas)
try {
    [Net.WebRequest]::DefaultWebProxy = [Net.WebRequest]::GetSystemWebProxy()
    [Net.WebRequest]::DefaultWebProxy.Credentials = [Net.CredentialCache]::DefaultCredentials
}
catch { }

# --------------------------------------------
# FUNÇÕES
# --------------------------------------------
function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($id)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Exit-Script {
    param([int]$Code = 0)
    Pause
    exit $Code
}

# Normaliza para Major.Minor.Build (7.4.6.0 e 7.4.6 passam a ser iguais)
function ConvertTo-Ver {
    param([string]$Text)
    $m = [regex]::Match("$Text", '^\d+\.\d+\.\d+')
    if ($m.Success) { return [version]$m.Value }
    return $null
}

# Baixa texto (substitui Invoke-RestMethod/Invoke-WebRequest, que só existem no PS 3.0+)
function Get-WebText {
    param([string]$Url)
    $wc = New-Object System.Net.WebClient
    try {
        $wc.Headers.Add("User-Agent", "PowerShell-Updater")
        $wc.Encoding = [System.Text.Encoding]::UTF8
        return $wc.DownloadString($Url)
    }
    finally { $wc.Dispose() }
}

# Converte dicionários/listas do JavaScriptSerializer em objetos com propriedades
function ConvertTo-PSObj {
    param($Obj)
    if ($Obj -is [System.Collections.IDictionary]) {
        $h = @{}
        foreach ($k in $Obj.Keys) { $h[$k] = ConvertTo-PSObj $Obj[$k] }
        return New-Object PSObject -Property $h
    }
    elseif (($Obj -is [System.Collections.IList]) -and ($Obj -isnot [string])) {
        $list = @()
        foreach ($i in $Obj) { $list += ,(ConvertTo-PSObj $i) }
        return ,$list
    }
    else { return $Obj }
}

# ConvertFrom-Json só existe no PS 3.0+; no 2.0 usa JavaScriptSerializer
function ConvertFrom-JsonCompat {
    param([string]$Json)
    if (Get-Command ConvertFrom-Json -ErrorAction SilentlyContinue) {
        return ConvertFrom-Json $Json
    }
    Add-Type -AssemblyName System.Web.Extensions
    $ser = New-Object System.Web.Script.Serialization.JavaScriptSerializer
    $ser.MaxJsonLength = [int]::MaxValue
    return ConvertTo-PSObj ($ser.DeserializeObject($Json))
}

# Get-FileHash só existe no PS 4.0+
function Get-Sha256 {
    param([string]$Path)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $fs = [System.IO.File]::OpenRead($Path)
    try { $bytes = $sha.ComputeHash($fs) }
    finally { $fs.Close() }
    return (($bytes | ForEach-Object { $_.ToString("X2") }) -join "")
}

# --------------------------------------------
# ELEVAÇÃO
# --------------------------------------------
if (-not (Test-Admin)) {
    $scriptPath = $MyInvocation.MyCommand.Path   # $PSCommandPath só existe no PS 3.0+
    if (-not $scriptPath) {
        Write-Host "Salve o script em um arquivo .ps1 e execute-o novamente." -ForegroundColor Red
        Exit-Script 1
    }
    Write-Host "Reabrindo como administrador..." -ForegroundColor Yellow
    $exe = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
    Start-Process $exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$scriptPath`"" -Verb RunAs
    exit
}
Write-Host "Executando como administrador.`n" -ForegroundColor Green

# --------------------------------------------
# COMPATIBILIDADE DO WINDOWS
# --------------------------------------------
$build = [Environment]::OSVersion.Version.Build
if ($build -lt 14393) {
    Write-Host "AVISO: Windows build $build. As versões atuais do PowerShell 7 exigem Windows 10 1607 (14393) ou superior." -ForegroundColor Yellow
    Write-Host "O script tentará achar a versão mais recente, mas ela pode não instalar neste sistema." -ForegroundColor Yellow
}

# --------------------------------------------
# ARQUITETURA (correto mesmo se rodar num PowerShell 32 bits em Windows 64 bits)
# --------------------------------------------
$osArch = $env:PROCESSOR_ARCHITEW6432
if (-not $osArch) { $osArch = $env:PROCESSOR_ARCHITECTURE }

switch ($osArch) {
    "AMD64" { $targetArch = "x64" }
    "ARM64" { $targetArch = "arm64" }
    "x86"   { $targetArch = "x86" }
    default {
        Write-Host "Arquitetura não suportada: $osArch" -ForegroundColor Red
        Exit-Script 1
    }
}
$msiPattern = "PowerShell-*-win-$targetArch.msi"
Write-Host "Arquitetura detectada: $targetArch" -ForegroundColor Cyan

# --------------------------------------------
# DESCOBRIR A MAIOR VERSÃO ESTÁVEL COM INSTALADOR PARA ESTA ARQUITETURA
# --------------------------------------------
try {
    Write-Host "Consultando releases no GitHub..." -ForegroundColor Cyan
    $json = Get-WebText "https://api.github.com/repos/PowerShell/PowerShell/releases?per_page=30"
    $releases = @(ConvertFrom-JsonCompat $json)
}
catch {
    Write-Host "ERRO: não foi possível consultar o GitHub: $($_.Exception.Message)" -ForegroundColor Red
    Exit-Script 1
}

# Ignora preview/RC/draft e ordena por número de versão (não por data: patches de
# versões antigas, como 7.4.x, podem ser publicados depois da 7.5.0)
$stable = @(
    $releases |
    Where-Object { (-not $_.prerelease) -and (-not $_.draft) } |
    ForEach-Object {
        $v = ConvertTo-Ver ($_.tag_name -replace '^v', '')
        if ($v) { New-Object PSObject -Property @{ Version = $v; Release = $_ } }
    } |
    Sort-Object Version -Descending
)

if ($stable.Count -eq 0) {
    Write-Host "Nenhuma release estável encontrada." -ForegroundColor Red
    Exit-Script 1
}

$newestVersion = $stable[0].Version
$selected = $null
$asset = $null
foreach ($item in $stable) {
    $a = $item.Release.assets | Where-Object { $_.name -like $msiPattern } | Select-Object -First 1
    if ($a) { $selected = $item; $asset = $a; break }
}

if (-not $selected) {
    Write-Host "Nenhum instalador MSI ($targetArch) encontrado nas releases recentes." -ForegroundColor Red
    Exit-Script 1
}

$latestVersion = $selected.Version
Write-Host "Versão selecionada: $latestVersion ($targetArch)" -ForegroundColor Green

# --------------------------------------------
# VERSÕES INSTALADAS (Registro)
# --------------------------------------------
Write-Host "`nProcurando versões instaladas..." -ForegroundColor Cyan

$uninstallPaths = @(
    "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
    "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*"
)

$installed = @()
foreach ($path in $uninstallPaths) {
    $found = @(
        Get-ItemProperty $path -ErrorAction SilentlyContinue |
        Where-Object { ($_.DisplayName -match '^PowerShell\s+\d') -and ($_.DisplayName -notmatch 'Preview') } |
        ForEach-Object {
            New-Object PSObject -Property @{
                Name            = $_.DisplayName
                Version         = (ConvertTo-Ver $_.DisplayVersion)
                UninstallString = $_.UninstallString
                QuietUninstall  = $_.QuietUninstallString
                ProductCode     = $_.PSChildName
            }
        }
    )
    $installed += $found
}

if ($installed.Count -eq 0) {
    Write-Host "Nenhuma versão PowerShell 7+ encontrada (o Windows PowerShell não é alterado)." -ForegroundColor Yellow
}
else {
    foreach ($pkg in $installed) { Write-Host "  - $($pkg.Name) ($($pkg.Version))" }
}

# --------------------------------------------
# PRECISA INSTALAR?
# --------------------------------------------
$upToDate = @($installed | Where-Object { $_.Version -and ($_.Version -ge $latestVersion) })
$needsInstall = ($upToDate.Count -eq 0)

# Cobre instalações fora do Registro (zip, winget etc.)
$pwsh = Get-Command pwsh -ErrorAction SilentlyContinue
if ($pwsh) {
    try {
        $runningVersion = ConvertTo-Ver (& $pwsh.Path -NoProfile -Command '$PSVersionTable.PSVersion.ToString()')
        if ($runningVersion -and ($runningVersion -ge $latestVersion)) { $needsInstall = $false }
    }
    catch { }
}

if (-not $needsInstall) {
    Write-Host "`nJá está na versão mais recente disponível para este sistema ($latestVersion)." -ForegroundColor Green
}
else {
    # ----------------------------------------
    # 1) BAIXAR E VALIDAR (antes de remover qualquer coisa)
    # ----------------------------------------
    $file = Join-Path $env:TEMP $asset.name
    $url  = $asset.browser_download_url
    Write-Host "`nBaixando $($asset.name)..." -ForegroundColor Cyan

    try {
        if (Test-Path $file) { Remove-Item $file -Force }

        try {
            # BITS mostra barra de progresso; no PS 2.0 é preciso importar o módulo
            Import-Module BitsTransfer -ErrorAction Stop
            Start-BitsTransfer -Source $url -Destination $file -DisplayName "PowerShell $latestVersion" -ErrorAction Stop
        }
        catch {
            Write-Host "BITS indisponível, usando WebClient (sem barra de progresso)..." -ForegroundColor Yellow
            if (Test-Path $file) { Remove-Item $file -Force }
            $wc = New-Object System.Net.WebClient
            try {
                $wc.Headers.Add("User-Agent", "PowerShell-Updater")
                $wc.DownloadFile($url, $file)
            }
            finally { $wc.Dispose() }
        }

        if ((-not (Test-Path $file)) -or ((Get-Item $file).Length -lt 1MB)) {
            throw "Download incompleto ou arquivo inválido."
        }

        # Hash publicado pelo GitHub (quando disponível)
        if ($asset.digest -match '^sha256:(.+)$') {
            if ((Get-Sha256 $file) -ne $Matches[1]) { throw "O hash SHA256 do arquivo não confere." }
            Write-Host "Hash SHA256 verificado." -ForegroundColor Green
        }

        # Assinatura digital da Microsoft
        $sig = Get-AuthenticodeSignature $file
        if (($sig.Status -ne 'Valid') -or ($sig.SignerCertificate.Subject -notmatch 'Microsoft Corporation')) {
            throw "Assinatura digital inválida ($($sig.Status))."
        }
        Write-Host "Assinatura digital verificada." -ForegroundColor Green
    }
    catch {
        Write-Host "ERRO no download/validação: $($_.Exception.Message)" -ForegroundColor Red
        Write-Host "Nenhuma versão antiga foi removida." -ForegroundColor Yellow
        if (Test-Path $file) { Remove-Item $file -Force -ErrorAction SilentlyContinue }
        Exit-Script 1
    }

    # ----------------------------------------
    # 2) REMOVER VERSÕES ANTIGAS
    # ----------------------------------------
    foreach ($pkg in $installed) {
        if ((-not $pkg.Version) -or ($pkg.Version -ge $latestVersion)) {
            Write-Host "`nMantendo $($pkg.Name) ($($pkg.Version))." -ForegroundColor Green
            continue
        }

        Write-Host "`nRemovendo $($pkg.Name) ($($pkg.Version))..." -ForegroundColor Yellow
        try {
            if ($pkg.ProductCode -match '^\{[0-9A-Fa-f\-]{36}\}$') {
                $p = Start-Process msiexec.exe -ArgumentList "/x $($pkg.ProductCode) /qn /norestart" -Wait -PassThru
            }
            else {
                if ($pkg.QuietUninstall) { $cmd = $pkg.QuietUninstall } else { $cmd = $pkg.UninstallString }
                $p = Start-Process cmd.exe -ArgumentList "/c $cmd" -Wait -PassThru -WindowStyle Hidden
            }

            if (@(0, 3010, 1605) -contains $p.ExitCode) {
                Write-Host "Removido." -ForegroundColor Green
            }
            else {
                Write-Host "Desinstalação retornou código $($p.ExitCode)." -ForegroundColor Yellow
            }
        }
        catch {
            Write-Host "Falha ao remover $($pkg.Name): $($_.Exception.Message)" -ForegroundColor Red
        }
    }

    # ----------------------------------------
    # 3) INSTALAR
    # ----------------------------------------
    Write-Host "`nInstalando $latestVersion..." -ForegroundColor Cyan
    $p = Start-Process msiexec.exe -ArgumentList "/i `"$file`" /passive /norestart ADD_PATH=1" -Wait -PassThru

    switch ($p.ExitCode) {
        0 {
            Write-Host "Instalação concluída com sucesso." -ForegroundColor Green
            Remove-Item $file -Force -ErrorAction SilentlyContinue
        }
        3010 {
            Write-Host "Instalação concluída. Reinicie o computador." -ForegroundColor Green
            Remove-Item $file -Force -ErrorAction SilentlyContinue
        }
        default {
            Write-Host "A instalação falhou (código $($p.ExitCode))." -ForegroundColor Red
            Write-Host "O instalador foi mantido em: $file" -ForegroundColor Yellow
        }
    }
}

# --------------------------------------------
# AVISO (só se a versão usada não for a mais recente do projeto)
# --------------------------------------------
if ($latestVersion -lt $newestVersion) {
    Write-Host "`n============================================================" -ForegroundColor Yellow
    Write-Host " AVISO: a versão mais recente do PowerShell é $newestVersion," -ForegroundColor Yellow
    Write-Host " mas não há instalador $targetArch para ela." -ForegroundColor Yellow
    Write-Host " Foi usada a $latestVersion, última com instalador compatível." -ForegroundColor Yellow
    Write-Host "============================================================" -ForegroundColor Yellow
}

Write-Host "`nProcesso finalizado." -ForegroundColor Cyan
Exit-Script 0
