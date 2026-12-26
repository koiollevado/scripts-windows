# Diagnostico de reinicializacao lenta (somente leitura). Executar como Administrador.
$log = Join-Path ([Environment]::GetFolderPath('Desktop')) ("log_reinicio_{0:yyyyMMdd_HHmm}.txt" -f (Get-Date))

function Secao($titulo, [scriptblock]$bloco) {
    "`r`n===== $titulo =====" | Out-File $log -Append -Encoding utf8
    try {
        $r = & $bloco | Out-String -Width 200
        if (-not $r.Trim()) { $r = "(nada encontrado)" }
    } catch { $r = "Nao foi possivel coletar: $($_.Exception.Message)" }
    $r | Out-File $log -Append -Encoding utf8
}

function Eventos($filtro, $max) {
    Get-WinEvent -FilterHashtable $filtro -MaxEvents $max -ErrorAction Stop |
        Select-Object TimeCreated, Id, ProviderName,
            @{n='Mensagem';e={ ($_.Message -replace '\s+', ' ') }} | Format-List
}

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole('Administrators')
"Gerado em $(Get-Date) | Administrador: $admin" | Out-File $log -Encoding utf8

Secao "Sistema" {
    Get-CimInstance Win32_OperatingSystem | Select-Object Caption, Version, LastBootUpTime,
        @{n='RAM_GB';e={[math]::Round($_.TotalVisibleMemorySize/1MB,1)}},
        @{n='RAM_livre_GB';e={[math]::Round($_.FreePhysicalMemory/1MB,1)}} | Format-List
    Get-CimInstance Win32_Processor | Select-Object Name | Format-List
}
Secao "Discos (tipo e saude)" { Get-PhysicalDisk | Select-Object FriendlyName, MediaType, HealthStatus, OperationalStatus | Format-Table -AutoSize }
Secao "Espaco livre" { Get-Volume | Where-Object DriveLetter | Select-Object DriveLetter, @{n='Livre_GB';e={[math]::Round($_.SizeRemaining/1GB,1)}}, @{n='Total_GB';e={[math]::Round($_.Size/1GB,1)}} | Format-Table -AutoSize }
Secao "Tempos de boot (ID 100) e desligamento (ID 200), em segundos" {
    Get-WinEvent -FilterHashtable @{LogName='Microsoft-Windows-Diagnostics-Performance/Operational'; Id=100,200} -MaxEvents 20 -ErrorAction Stop | ForEach-Object {
        $d = @{}; ([xml]$_.ToXml()).Event.EventData.Data | ForEach-Object { $d[$_.Name] = $_.'#text' }
        $ms = if ($_.Id -eq 100) { $d['BootTime'] } else { $d['ShutdownTime'] }
        [pscustomobject]@{ Data=$_.TimeCreated; ID=$_.Id; Segundos=[math]::Round([double]$ms/1000,1) }
    } | Format-Table -AutoSize
}
Secao "Itens que atrasaram boot ou desligamento" { Eventos @{LogName='Microsoft-Windows-Diagnostics-Performance/Operational'; Id=(101..110 + 201..203)} 30 }
Secao "Reinicios e desligamentos recentes" { Eventos @{LogName='System'; Id=41,1074,6005,6006,6008} 20 }
Secao "Erros de disco e servicos (7 dias)" { Eventos @{LogName='System'; ProviderName='disk','Ntfs','Microsoft-Windows-Ntfs','Service Control Manager','storahci','stornvme'; Level=1,2,3; StartTime=(Get-Date).AddDays(-7)} 30 }
Secao "Programas na inicializacao" { Get-CimInstance Win32_StartupCommand | Select-Object Name, Location | Format-Table -AutoSize }
Secao "Atualizacoes recentes" { Get-HotFix | Sort-Object InstalledOn -Descending | Select-Object -First 10 HotFixID, InstalledOn | Format-Table -AutoSize }
Secao "Reinicio pendente" {
    "Windows Update: " + (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired')
    "Componentes: " + (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending')
}

Write-Host "Log salvo em: $log"
Read-Host "Pressione Enter para fechar"
