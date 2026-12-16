# Instalador de Forever Mobile: instala el addon y Forever Mobile Companion (fotos reales y actualizaciones automáticas).
# Solo hace falta ejecutarlo una vez: después el Companion arranca con Windows y se actualiza solo.
$ErrorActionPreference = 'Stop'
$src = Split-Path -Parent $MyInvocation.MyCommand.Path          # carpeta Companion del paquete
$pkgAddon = Join-Path (Split-Path -Parent $src) 'ForeverMobile'  # addon que viene en el paquete (si viene)
# descargado como ZIP desde la página de GitHub (Code > Download ZIP): el addon está en addon\ForeverMobile
if (-not (Test-Path (Join-Path $pkgAddon 'ForeverMobile.toc'))) { $pkgAddon = Join-Path (Split-Path -Parent $src) 'addon\ForeverMobile' }
$dst = Join-Path $env:LOCALAPPDATA 'ForeverMobile'               # aquí vive el Companion

function Test-Admin {
  $p = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
  return $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Stop-Companion {
  Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like '*Revelador.ps1*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
  Start-Sleep -Milliseconds 800
}

Write-Host ''
Write-Host '  Instalador de Forever Mobile' -ForegroundColor Green
Write-Host ''

# 1. Companion en AppData
Stop-Companion
New-Item -ItemType Directory -Force -Path $dst | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $dst 'imagenes') | Out-Null
if ((Resolve-Path $src).Path.TrimEnd('\') -ne (Resolve-Path $dst).Path.TrimEnd('\')) {
  foreach ($f in (Get-ChildItem $src -File)) {
    if ($f.Name -in @('config.json', 'companion.log')) { continue }
    Copy-Item $f.FullName (Join-Path $dst $f.Name) -Force
  }
}
$compDir = $dst
. (Join-Path $dst 'Comun.ps1')
. (Join-Path $dst 'Actualizar.ps1')
Write-Host ('  Companion ' + $script:compVersion + ' instalado en: ' + $dst)

# 2. Buscar WoW (si no lo encuentra, o no es la buena, te deja elegir la carpeta o escribirla)
$wow = Find-WoWRoot
if ($wow) {
  Write-Host ('  He encontrado World of Warcraft en: ' + $wow) -ForegroundColor Cyan
  $ok = Read-Host '  ¿Es ahí donde juegas a WoW Forever? Pulsa Intro si es correcto, o escribe N para elegir otra carpeta'
  if ($ok -match '^\s*[nN]') { $wow = $null }
}
if (-not $wow) {
  Write-Host '  No encuentro World of Warcraft automáticamente. Elige su carpeta en la ventana que se abre...' -ForegroundColor Yellow
  try {
    Add-Type -AssemblyName System.Windows.Forms
    $owner = New-Object System.Windows.Forms.Form -Property @{ TopMost = $true; ShowInTaskbar = $false }
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = 'Elige la carpeta "World of Warcraft" (o la carpeta _forever_ de dentro).'
    $dlg.ShowNewFolderButton = $false
    if ($dlg.ShowDialog($owner) -eq 'OK') { $wow = Resolve-WoWRoot $dlg.SelectedPath }
    $owner.Dispose()
  } catch { }
}
while (-not $wow) {
  Write-Host ''
  Write-Host '  Escribe o pega la ruta de la carpeta "World of Warcraft" (por ejemplo D:\Juegos\World of Warcraft)' -ForegroundColor Yellow
  $p = (Read-Host '  Ruta (deja vacío para salir)').Trim('" ')
  if (-not $p) { Write-Host '  Instalación cancelada.' -ForegroundColor Red; exit 1 }
  $wow = Resolve-WoWRoot $p
  if (-not $wow) { Write-Host '  En esa carpeta no veo World of Warcraft. Prueba otra vez.' -ForegroundColor Red }
}
Write-Host ('  World of Warcraft encontrado en: ' + $wow)
$flavor = Join-Path $wow '_forever_'
if (-not (Test-Path $flavor)) {
  $opts = @(Get-ChildItem $wow -Directory | Where-Object { $_.Name -like '_*_' -and (Get-ChildItem $_.FullName -Filter 'Wow*.exe' -ErrorAction SilentlyContinue) })
  if ($opts.Count -eq 0) { Write-Host "  No encuentro ninguna versión del juego en $wow" -ForegroundColor Red; exit 1 }
  if ($opts.Count -eq 1) { $flavor = $opts[0].FullName }
  else {
    Write-Host '  No encuentro _forever_. ¿En qué versión lo instalo?'
    for ($i = 0; $i -lt $opts.Count; $i++) { Write-Host ("   " + ($i + 1) + ") " + $opts[$i].Name) }
    $n = [int](Read-Host '  Número')
    $flavor = $opts[$n - 1].FullName
  }
}
$addons = Join-Path $flavor 'Interface\AddOns'
$addon  = Join-Path $addons 'ForeverMobile'
$old    = Join-Path $addons 'AzerothMovil'   # nombre antiguo del addon

# 3. Addon (si viene en el paquete y es igual o más nuevo que el instalado)
try {
  # tus imágenes propias (antes estaban dentro del addon) pasan a la carpeta del Companion
  foreach ($base in @($old, $addon)) {
    $img = Join-Path $base 'imagenes'
    if (Test-Path $img) {
      Get-ChildItem $img -File | ForEach-Object { Copy-Item $_.FullName (Join-Path $dst 'imagenes') -Force }
      Remove-Item $img -Recurse -Force -ErrorAction SilentlyContinue
    }
  }
  if (Test-Path (Join-Path $pkgAddon 'ForeverMobile.toc')) {
    $haveV = if (Test-AddonDir $addon) { Get-AddonVersion $addon } else { '0.0.0' }
    $pkgV = Get-AddonVersion $pkgAddon
    if (-not (Test-NewerVersion $haveV $pkgV)) {
      Install-AddonFiles $pkgAddon $addon
      Write-Host ('  Addon ' + $pkgV + ' instalado en: ' + $addon)
    } else {
      Write-Host ('  Ya tienes el addon ' + $haveV + ' (más nuevo que el del paquete).')
    }
  } elseif (-not (Test-AddonDir $addon)) {
    Write-Host '  Este paquete no trae el addon: instálalo desde CurseForge (Forever Mobile).' -ForegroundColor Yellow
  }

  # 4. Lo que quede de versiones anteriores
  New-Item -ItemType Directory -Force -Path (Join-Path $addon 'fotos') | Out-Null
  if (Test-Path $old) {
    Write-Host '  Pasando tus fotos de la versión anterior (Azeroth Móvil)...'
    $from = Join-Path $old 'fotos'
    if (Test-Path $from) {
      Get-ChildItem $from -File | Where-Object { $_.Name -notlike 'AzerothMovil*.lua' -and $_.Name -notlike 'ForeverMobile*.lua' } |
        ForEach-Object { Copy-Item $_.FullName (Join-Path $addon ('fotos\' + $_.Name)) -Force }
    }
    Remove-Item $old -Recurse -Force -ErrorAction SilentlyContinue
    if (Test-Path $old) { Write-Host '  No pude borrar la carpeta antigua AzerothMovil: bórrala tú cuando quieras.' -ForegroundColor Yellow }
  }
  foreach ($f in @('fotos\AzerothMovilDatos.lua', 'fotos\AzerothMovilLFL.lua')) {
    Remove-Item (Join-Path $addon $f) -Force -ErrorAction SilentlyContinue
  }
} catch {
  if (-not (Test-Admin)) {
    Write-Host '  Windows no me deja escribir en la carpeta de WoW: te pido permiso de administrador...' -ForegroundColor Yellow
    Start-Process powershell -Verb RunAs -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -File "' + $PSCommandPath + '"')
    exit
  }
  throw
}

# Datos guardados del juego con el nombre antiguo: se copian al nuevo
Get-ChildItem (Join-Path $flavor 'WTF\Account') -Directory -ErrorAction SilentlyContinue | ForEach-Object {
  $sv = Join-Path $_.FullName 'SavedVariables'
  $o = Join-Path $sv 'AzerothMovil.lua'
  $n = Join-Path $sv 'ForeverMobile.lua'
  if ((Test-Path $o) -and -not (Test-Path $n)) { Copy-Item $o $n -Force }
}

# 5. Configuración y accesos directos
$cfg = Read-CompConfig
$cfg.addonDir = $addon
Save-CompConfig $cfg

$sh = New-Object -ComObject WScript.Shell
$wscript = Join-Path $env:WINDIR 'System32\wscript.exe'
$vbs = Join-Path $dst 'ReveladorOculto.vbs'
$startup = [Environment]::GetFolderPath('Startup')
$desk = [Environment]::GetFolderPath('Desktop')
foreach ($n in @('Azeroth Movil - Revelador de fotos.lnk', 'Forever Mobile - Revelador de fotos.lnk')) {
  Remove-Item (Join-Path $startup $n) -ErrorAction SilentlyContinue
}
Remove-Item (Join-Path $desk 'Imagenes Azeroth Movil.lnk') -ErrorAction SilentlyContinue

$s = $sh.CreateShortcut((Join-Path $startup 'Forever Mobile Companion.lnk'))
$s.TargetPath = $wscript
$s.Arguments = '"' + $vbs + '"'
$s.WorkingDirectory = $dst
$s.Description = 'Forever Mobile Companion: revela las fotos del móvil y mantiene el addon al día'
$s.Save()

$l = $sh.CreateShortcut((Join-Path $desk 'Imagenes Forever Mobile.lnk'))
$l.TargetPath = (Join-Path $dst 'imagenes')
$l.Description = 'Mete aquí imágenes para usarlas de foto de perfil o fondo en Forever Mobile'
$l.Save()

# 6. Arrancar el Companion
Start-Process $wscript -ArgumentList ('"' + $vbs + '"')

Write-Host ''
Write-Host '  ¡Listo! Forever Mobile está instalado.' -ForegroundColor Green
Write-Host '  - El Companion funciona oculto, arranca con Windows y se actualiza solo (y el addon también).'
Write-Host '  - En el escritorio tienes la carpeta "Imagenes Forever Mobile" para tus imágenes propias.'
Write-Host '  - Si tenías WoW abierto, ciérralo y ábrelo otra vez.'
Write-Host ''
Write-Host '  Forever Mobile es gratis. Si te gusta, invítame a un café: paypal.me/xMysclaw' -ForegroundColor Yellow
Write-Host ''
if (Test-Admin) { Read-Host '  Pulsa Intro para cerrar' }
