# Forever Mobile Companion - actualizaciones automáticas desde GitHub
# Mira la última versión publicada en el repositorio de repo.txt. Si hay algo nuevo:
#   - el Companion se descarga, se comprueba (huella SHA-256), se reemplaza y se reinicia solo;
#   - el addon se actualiza solo si ya está instalado y WoW está cerrado (respeta tus fotos).
# Solo descarga de github.com por HTTPS y nunca ejecuta nada que no haya pasado la comprobación.

$script:updRepo = ''
$repoFile = Join-Path $compDir 'repo.txt'
if (Test-Path $repoFile) { $script:updRepo = ([string](Get-Content $repoFile -TotalCount 1)).Trim() }
$script:updLast = [datetime]::MinValue
$script:updEvery = [TimeSpan]::FromHours(6)
$script:updHeaders = @{ 'User-Agent' = 'ForeverMobile-Companion'; 'Accept' = 'application/vnd.github+json' }
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { }

function Test-GitHubUrl($u) {
  try {
    $h = ([Uri]$u).Host
    return ([Uri]$u).Scheme -eq 'https' -and ($h -eq 'github.com' -or $h -eq 'api.github.com' -or $h -like '*.githubusercontent.com')
  } catch { return $false }
}

function Get-FileSha256($path) {
  $sha = [Security.Cryptography.SHA256]::Create()
  $fs = [IO.File]::OpenRead($path)
  try { return (($sha.ComputeHash($fs) | ForEach-Object { $_.ToString('x2') }) -join '') } finally { $fs.Close(); $sha.Dispose() }
}

function Get-Asset($rel, $name) {
  foreach ($a in @($rel.assets)) { if ($a.name -eq $name) { return $a } }
  return $null
}

# Descarga un archivo de la versión publicada y comprueba su huella con manifest.json
function Get-VerifiedAsset($rel, $manifest, $name, $tmpDir) {
  $a = Get-Asset $rel $name
  if (-not $a -or -not (Test-GitHubUrl $a.browser_download_url)) { throw "falta $name en la versión publicada" }
  $expected = [string]$manifest.sha256.$name
  if ($expected -notmatch '^[0-9a-f]{64}$') { throw "manifest.json no trae la huella de $name" }
  $out = Join-Path $tmpDir $name
  $old = $ProgressPreference; $ProgressPreference = 'SilentlyContinue'
  try { Invoke-WebRequest -Uri $a.browser_download_url -OutFile $out -UseBasicParsing -Headers @{ 'User-Agent' = 'ForeverMobile-Companion' } -TimeoutSec 300 }
  finally { $ProgressPreference = $old }
  $got = Get-FileSha256 $out
  if ($got -ne $expected) { Remove-Item $out -Force -ErrorAction SilentlyContinue; throw "la huella de $name no coincide: descarga descartada" }
  return $out
}

function Expand-Zip($zip, $dest) {
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  if (Test-Path $dest) { Remove-Item $dest -Recurse -Force }
  [IO.Compression.ZipFile]::ExtractToDirectory($zip, $dest)
}

function Update-Companion($rel, $manifest) {
  $tmp = Join-Path $env:TEMP ('fm_upd_' + [guid]::NewGuid().ToString('N'))
  New-Item -ItemType Directory -Force -Path $tmp | Out-Null
  try {
    $zip = Get-VerifiedAsset $rel $manifest 'ForeverMobile-Companion.zip' $tmp
    $ex = Join-Path $tmp 'c'
    Expand-Zip $zip $ex
    if (-not (Test-Path (Join-Path $ex 'Revelador.ps1')) -or -not (Test-Path (Join-Path $ex 'version.txt'))) { throw 'el paquete del Companion está incompleto' }
    # se copian los archivos nuevos; tus imágenes, tu configuración y el registro se quedan
    foreach ($f in (Get-ChildItem $ex -File)) {
      if ($f.Name -in @('config.json', 'companion.log')) { continue }
      Copy-Item $f.FullName (Join-Path $compDir $f.Name) -Force
    }
    Write-CompLog ('Companion actualizado a ' + $manifest.companion)
    return $true
  } finally {
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
  }
}

function Test-WoWRunning {
  return [bool](Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match '^Wow' })
}

function Update-Addon($rel, $manifest, $addonDir) {
  $tmp = Join-Path $env:TEMP ('fm_upd_' + [guid]::NewGuid().ToString('N'))
  New-Item -ItemType Directory -Force -Path $tmp | Out-Null
  try {
    $zip = Get-VerifiedAsset $rel $manifest 'ForeverMobile-Addon.zip' $tmp
    $ex = Join-Path $tmp 'a'
    Expand-Zip $zip $ex
    $new = Join-Path $ex 'ForeverMobile'
    if (-not (Test-Path (Join-Path $new 'ForeverMobile.toc'))) { throw 'el paquete del addon está incompleto' }
    Install-AddonFiles $new $addonDir
    Write-CompLog ('Addon actualizado a ' + $manifest.addon)
    return $true
  } finally {
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
  }
}

# Copia el addon nuevo encima del instalado. La carpeta "fotos" (tus fotos reveladas) no se toca,
# y se quitan los archivos que ya no forman parte del addon.
function Install-AddonFiles($from, $to) {
  New-Item -ItemType Directory -Force -Path $to | Out-Null
  $keep = @{}
  foreach ($rel in @(Get-ChildItem $from -Recurse -File -Name)) {
    $keep[$rel.ToLower()] = $true
    $dst = Join-Path $to $rel
    if ($rel -like 'fotos\*' -and (Test-Path $dst)) { continue }   # los datos de tus fotos ya están: no se pisan con los vacíos
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dst) | Out-Null
    Copy-Item (Join-Path $from $rel) $dst -Force
  }
  foreach ($rel in @(Get-ChildItem $to -Recurse -File -Name)) {
    if ($rel -like 'fotos\*') { continue }
    if (-not $keep.ContainsKey($rel.ToLower())) { Remove-Item (Join-Path $to $rel) -Force -ErrorAction SilentlyContinue }
  }
}

# ---------- Actualizaciones directas desde el código del repositorio (sin releases) ----------
# update/manifest.json lista cada archivo del addon y del Companion con su huella SHA-256.
# Solo se descargan los archivos que han cambiado, y todos se comprueban antes de instalar nada.
function Get-RawUrl($path) {
  $parts = $path -split '/' | ForEach-Object { [Uri]::EscapeDataString($_) }
  return 'https://raw.githubusercontent.com/' + $script:updRepo + '/main/' + ($parts -join '/')
}

function Get-RepoManifest {
  $u = (Get-RawUrl 'update/manifest.json') + '?t=' + [DateTime]::UtcNow.Ticks
  return Invoke-RestMethod -Uri $u -Headers @{ 'User-Agent' = 'ForeverMobile-Companion' } -TimeoutSec 30
}

# Prepara en $stage una copia completa de una parte (addon o companion) con lo nuevo.
# $prefix: 'addon/ForeverMobile/' o 'companion/'. $localDir: dónde está instalada ahora.
function Build-Stage($manifest, $prefix, $localDir, $stage, [switch]$KeepFotos) {
  $n = 0
  foreach ($prop in $manifest.files.PSObject.Properties) {
    $rp = [string]$prop.Name
    if (-not $rp.StartsWith($prefix)) { continue }
    $rel = $rp.Substring($prefix.Length)
    if ($rel -match '\.\.' -or $rel -match '^[\\/]' -or $rel -match ':') { throw "ruta no válida en el manifiesto: $rel" }
    $expected = [string]$prop.Value
    if ($expected -notmatch '^[0-9a-f]{64}$') { throw "huella no válida para $rel" }
    $relWin = $rel -replace '/', '\'
    $dst = Join-Path $stage $relWin
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dst) | Out-Null
    $local = if ($localDir) { Join-Path $localDir $relWin } else { $null }
    if ($local -and (Test-Path $local)) {
      if ($KeepFotos -and $relWin -like 'fotos\*') { Copy-Item $local $dst -Force; continue }
      if ((Get-FileSha256 $local) -eq $expected) { Copy-Item $local $dst -Force; continue }
    }
    $old = $ProgressPreference; $ProgressPreference = 'SilentlyContinue'
    try { Invoke-WebRequest -Uri (Get-RawUrl $rp) -OutFile $dst -UseBasicParsing -Headers @{ 'User-Agent' = 'ForeverMobile-Companion' } -TimeoutSec 300 }
    finally { $ProgressPreference = $old }
    if ((Get-FileSha256 $dst) -ne $expected) { throw "la huella de $rel no coincide (GitHub aún no tiene la versión nueva en caché): se reintentará" }
    $n++
  }
  return $n
}

function Update-AddonFromRepo($manifest, $addonDir) {
  $tmp = Join-Path $env:TEMP ('fm_upd_' + [guid]::NewGuid().ToString('N'))
  try {
    $n = Build-Stage $manifest 'addon/ForeverMobile/' $addonDir $tmp -KeepFotos
    if (-not (Test-Path (Join-Path $tmp 'ForeverMobile.toc'))) { throw 'el addon del repositorio está incompleto' }
    Install-AddonFiles $tmp $addonDir
    Write-CompLog ('Addon actualizado a ' + $manifest.addon + ' (' + $n + ' archivos nuevos)')
  } finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}

function Update-CompanionFromRepo($manifest) {
  $tmp = Join-Path $env:TEMP ('fm_upd_' + [guid]::NewGuid().ToString('N'))
  try {
    Build-Stage $manifest 'companion/' $compDir $tmp | Out-Null
    if (-not (Test-Path (Join-Path $tmp 'Revelador.ps1')) -or -not (Test-Path (Join-Path $tmp 'version.txt'))) { throw 'el Companion del repositorio está incompleto' }
    foreach ($f in (Get-ChildItem $tmp -File)) {
      if ($f.Name -in @('config.json', 'companion.log')) { continue }
      Copy-Item $f.FullName (Join-Path $compDir $f.Name) -Force
    }
    Write-CompLog ('Companion actualizado a ' + $manifest.companion)
    return $true
  } finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}

# Se llama en cada vuelta del revelador. Devuelve $true si el Companion se actualizó (hay que reiniciarlo).
# Primero mira el código del repositorio; si no puede, prueba con la última release publicada.
function Step-Update($addonDir, [switch]$Force) {
  if (-not $script:updRepo -or $script:updRepo -notmatch '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$') { return $false }
  if (-not $Force -and ((Get-Date) - $script:updLast) -lt $script:updEvery) { return $false }
  $script:updLast = Get-Date
  $manifest = $null
  try { $manifest = Get-RepoManifest } catch { Write-CompLog ('Sin manifiesto en el repositorio: ' + $_.Exception.Message) }
  if ($manifest -and $manifest.files) {
    try {
      if ($addonDir -and (Test-AddonDir $addonDir) -and (Test-NewerVersion ([string]$manifest.addon) (Get-AddonVersion $addonDir))) {
        if (Test-WoWRunning) {
          $script:updLast = (Get-Date).AddHours(-6).AddMinutes(10)
        } else {
          Update-AddonFromRepo $manifest $addonDir
        }
      }
      if (Test-NewerVersion ([string]$manifest.companion) $script:compVersion) {
        return (Update-CompanionFromRepo $manifest)
      }
    } catch {
      Write-CompLog ('Actualizando desde el repositorio: ' + $_.Exception.Message)
      $script:updLast = (Get-Date).AddHours(-6).AddMinutes(15)   # se reintenta en 15 minutos
    }
    return $false
  }
  return (Step-UpdateRelease $addonDir)
}

function Step-UpdateRelease($addonDir) {
  try {
    $rel = Invoke-RestMethod -Uri ('https://api.github.com/repos/' + $script:updRepo + '/releases/latest') -Headers $script:updHeaders -TimeoutSec 30
    $ma = Get-Asset $rel 'manifest.json'
    if (-not $ma -or -not (Test-GitHubUrl $ma.browser_download_url)) { return $false }
    $manifest = Invoke-RestMethod -Uri $ma.browser_download_url -Headers @{ 'User-Agent' = 'ForeverMobile-Companion' } -TimeoutSec 30

    if ($addonDir -and (Test-AddonDir $addonDir) -and (Test-NewerVersion ([string]$manifest.addon) (Get-AddonVersion $addonDir))) {
      if (Test-WoWRunning) {
        $script:updLast = (Get-Date).AddHours(-6).AddMinutes(10)   # WoW abierto: se reintenta en 10 minutos
      } else {
        try { Update-Addon $rel $manifest $addonDir | Out-Null } catch { Write-CompLog ('No se pudo actualizar el addon: ' + $_.Exception.Message) }
      }
    }
    if (Test-NewerVersion ([string]$manifest.companion) $script:compVersion) {
      return (Update-Companion $rel $manifest)
    }
  } catch {
    Write-CompLog ('Comprobando actualizaciones: ' + $_.Exception.Message)
  }
  return $false
}
