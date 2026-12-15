# Desinstala Forever Mobile Companion (el addon se queda; quítalo desde CurseForge o borrando su carpeta).
# Tus imágenes propias se guardan en el escritorio, en "Imagenes Forever Mobile (copia)".
$dir = Split-Path -Parent $MyInvocation.MyCommand.Path

Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
  Where-Object { $_.CommandLine -like '*Revelador.ps1*' } |
  ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

$startup = [Environment]::GetFolderPath('Startup')
$desk = [Environment]::GetFolderPath('Desktop')
foreach ($n in @('Forever Mobile Companion.lnk', 'Forever Mobile - Revelador de fotos.lnk', 'Azeroth Movil - Revelador de fotos.lnk')) {
  Remove-Item (Join-Path $startup $n) -ErrorAction SilentlyContinue
}
Remove-Item (Join-Path $desk 'Imagenes Forever Mobile.lnk') -ErrorAction SilentlyContinue

$img = Join-Path $dir 'imagenes'
if ((Test-Path $img) -and (Get-ChildItem $img -File -ErrorAction SilentlyContinue)) {
  $copy = Join-Path $desk 'Imagenes Forever Mobile (copia)'
  New-Item -ItemType Directory -Force -Path $copy | Out-Null
  Copy-Item (Join-Path $img '*') $copy -Force
}

Write-Host ''
Write-Host '  Forever Mobile Companion desinstalado.' -ForegroundColor Yellow
Write-Host '  Ya no se revelarán fotos nuevas ni se buscarán actualizaciones.'
Write-Host ''
Set-Location $env:TEMP
Remove-Item $dir -Recurse -Force -ErrorAction SilentlyContinue
