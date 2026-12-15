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

# Carpeta "World of Warcraft" (sin preguntar nada: el Companion funciona oculto).
# Busca en el registro, en los datos de Battle.net y en todos los discos.
function Test-WoWRoot($p) {
  if (-not $p -or -not (Test-Path $p)) { return $false }
  return [bool](Get-ChildItem $p -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -like '_*_' -and ((Test-Path (Join-Path $_.FullName 'Interface')) -or (Get-ChildItem $_.FullName -Filter 'Wow*.exe' -ErrorAction SilentlyContinue)) })
}

# Si te dan una carpeta de dentro (_forever_, Interface, AddOns...), sube hasta "World of Warcraft"
function Resolve-WoWRoot($p) {
  $d = $p
  for ($i = 0; $i -lt 5 -and $d; $i++) {
    if (Test-WoWRoot $d) { return $d.TrimEnd('\') }
    $d = Split-Path -Parent $d
  }
  return $null
}

function Find-WoWRoot {
  $cands = New-Object System.Collections.Generic.List[string]
  foreach ($k in @('HKLM:\SOFTWARE\WOW6432Node\Blizzard Entertainment\World of Warcraft',
                   'HKLM:\SOFTWARE\Blizzard Entertainment\World of Warcraft')) {
    try { $p = (Get-ItemProperty $k -ErrorAction Stop).InstallPath; if ($p) { $cands.Add($p) } } catch { }
  }
  foreach ($k in @('HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
                   'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*')) {
    try {
      Get-ItemProperty $k -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -like 'World of Warcraft*' -and $_.InstallLocation } |
        ForEach-Object { $cands.Add($_.InstallLocation) }
    } catch { }
  }
  # Battle.net guarda las carpetas de sus juegos en product.db
  try {
    $db = Join-Path $env:ProgramData 'Battle.net\Agent\product.db'
    if (Test-Path $db) {
      $txt = [Text.Encoding]::UTF8.GetString([IO.File]::ReadAllBytes($db))
      foreach ($m in [regex]::Matches($txt, '[A-Za-z]:[\\/][^\x00-\x1f"<>|*?]{0,200}?World of Warcraft')) { $cands.Add(($m.Value -replace '/', '\')) }
    }
  } catch { }
  # además, los sitios habituales de cada disco (C:, D:, E:...)
  $drives = @(Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue | ForEach-Object { $_.Root })
  $rel = @('World of Warcraft', 'Program Files (x86)\World of Warcraft', 'Program Files\World of Warcraft',
           'Games\World of Warcraft', 'Juegos\World of Warcraft', 'Blizzard\World of Warcraft',
           'Battle.net\World of Warcraft', 'Program Files (x86)\Battle.net\World of Warcraft')
  foreach ($d in $drives) { foreach ($r in $rel) { $cands.Add((Join-Path $d $r)) } }
  # Puede haber restos de una instalación vieja en otro disco: gana la carpeta que tiene WoW Forever (_forever_)
  $found = New-Object System.Collections.Generic.List[string]
  foreach ($c in $cands) {
    $r = Resolve-WoWRoot $c
    if ($r -and -not $found.Contains($r)) { $found.Add($r) }
  }
  foreach ($r in $found) { if (Test-Path (Join-Path $r '_forever_\Interface')) { return $r } }
  foreach ($r in $found) { if (Test-Path (Join-Path $r '_forever_')) { return $r } }
  if ($found.Count -gt 0) { return $found[0] }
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
