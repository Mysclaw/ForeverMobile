# Forever Mobile Companion - utilidades comunes (buscar WoW y el addon, configuración)
# Lo cargan Revelador.ps1, Actualizar.ps1 e Instalar.ps1.

$script:compVersionFile = Join-Path $compDir 'version.txt'
$script:compConfigFile  = Join-Path $compDir 'config.json'
$script:compVersion = '0.0.0'
if (Test-Path $script:compVersionFile) { $script:compVersion = ([string](Get-Content $script:compVersionFile -TotalCount 1)).Trim() }

function Read-CompConfig {
  $c = @{}
  if (Test-Path $script:compConfigFile) {
    try {
      $j = Get-Content $script:compConfigFile -Raw -Encoding UTF8 | ConvertFrom-Json
      foreach ($p in $j.PSObject.Properties) { $c[$p.Name] = $p.Value }
    } catch { }
  }
  return $c
}

function Save-CompConfig($c) {
  $utf8 = New-Object Text.UTF8Encoding($false)
  [IO.File]::WriteAllText($script:compConfigFile, ($c | ConvertTo-Json), $utf8)
}

# Carpeta "World of Warcraft" (sin preguntar nada: el Companion funciona oculto)
function Find-WoWRoot {
  $keys = 'HKLM:\SOFTWARE\WOW6432Node\Blizzard Entertainment\World of Warcraft',
          'HKLM:\SOFTWARE\Blizzard Entertainment\World of Warcraft'
  foreach ($k in $keys) {
    try {
      $p = (Get-ItemProperty $k -ErrorAction Stop).InstallPath
      if ($p) {
        $p = $p.TrimEnd('\')
        if ((Split-Path -Leaf $p) -like '_*_') { $p = Split-Path -Parent $p }
        if (Test-Path $p) { return $p }
      }
    } catch { }
  }
  foreach ($p in @("${env:ProgramFiles(x86)}\World of Warcraft", "$env:ProgramFiles\World of Warcraft",
                   'C:\World of Warcraft', 'D:\World of Warcraft', 'E:\World of Warcraft',
                   'D:\Games\World of Warcraft', 'D:\Juegos\World of Warcraft')) {
    if (Test-Path $p) { return $p }
  }
  return $null
}

function Test-AddonDir($d) {
  return ($d -and (Test-Path (Join-Path $d 'ForeverMobile.toc')))
}

# Carpeta del addon (Interface\AddOns\ForeverMobile). La guarda en config.json para no buscarla cada vez.
function Find-AddonDir {
  $c = Read-CompConfig
  if (Test-AddonDir $c.addonDir) { return [string]$c.addonDir }
  $root = Find-WoWRoot
  if (-not $root) { return $null }
  $flavors = @(Get-ChildItem $root -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -like '_*_' })
  $flavors = @($flavors | Sort-Object { if ($_.Name -eq '_forever_') { 0 } else { 1 } })
  foreach ($f in $flavors) {
    $d = Join-Path $f.FullName 'Interface\AddOns\ForeverMobile'
    if (Test-AddonDir $d) {
      $c.addonDir = $d
      Save-CompConfig $c
      return $d
    }
  }
  return $null
}

# Versión del addon instalado, leída de su .toc
function Get-AddonVersion($d) {
  try {
    $line = Get-Content (Join-Path $d 'ForeverMobile.toc') -Encoding UTF8 | Where-Object { $_ -match '^## Version:' } | Select-Object -First 1
    if ($line) { return ($line -replace '^## Version:\s*', '').Trim() }
  } catch { }
  return '0.0.0'
}

function Test-NewerVersion($remote, $local) {
  try { return ([version]($remote -replace '^v', '')) -gt ([version]($local -replace '^v', '')) } catch { return $false }
}

function Write-CompLog($msg) {
  try {
    $f = Join-Path $compDir 'companion.log'
    if ((Test-Path $f) -and (Get-Item $f).Length -gt 200KB) { Remove-Item $f -Force }
    Add-Content -Path $f -Value ((Get-Date).ToString('yyyy-MM-dd HH:mm:ss') + '  ' + $msg) -Encoding UTF8
  } catch { }
}
