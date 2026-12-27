<# :
@echo off
set "SCRIPT=%~f0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -Command "iex ((Get-Content -LiteralPath $env:SCRIPT) -join [char]10)"
exit /b %errorlevel%
#>

# ===== Configuracao =====
$pasta  = 'C:\Wallpapers'
$estilo = '10'   # 10=Preencher  6=Ajustar  2=Esticar  0=Centralizar
$log    = Join-Path $env:LOCALAPPDATA 'trocar_papel_parede.log'
$chave  = 'HKCU:\Control Panel\Desktop'

try {
    # Lista as imagens da pasta
    $imagens = @(Get-ChildItem -LiteralPath $pasta -File -ErrorAction Stop |
        Where-Object { '.jpg', '.jpeg', '.png', '.bmp' -contains $_.Extension })
    if ($imagens.Count -eq 0) { throw "Nenhuma imagem encontrada em $pasta" }

    # Sorteia uma imagem diferente da atual
    $atual = (Get-ItemProperty -Path $chave).WallPaper
    $opcoes = @($imagens | Where-Object { $_.FullName -ne $atual })
    if ($opcoes.Count -eq 0) { $opcoes = $imagens }
    $imagem = (Get-Random -InputObject $opcoes).FullName

    Set-ItemProperty -Path $chave -Name WallpaperStyle -Value $estilo
    Set-ItemProperty -Path $chave -Name TileWallpaper -Value '0'

    # Aplica pela API do Windows (atualiza a tela na hora)
    Add-Type -TypeDefinition @'
using System.Runtime.InteropServices;
public static class Papel {
    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    public static extern bool SystemParametersInfo(uint acao, uint param, string caminho, uint flags);
}
'@
    if (-not [Papel]::SystemParametersInfo(20, 0, $imagem, 3)) {
        throw "O Windows nao aceitou a imagem: $imagem"
    }

    Set-Content -LiteralPath $log -Value "$(Get-Date)  OK    $imagem"
}
catch {
    Set-Content -LiteralPath $log -Value "$(Get-Date)  ERRO  $($_.Exception.Message)"
    Write-Host $_.Exception.Message
    exit 1
}
