# Forever Mobile - sincronización de LFL con el servidor (fotos reales)
# Lo carga Revelador.ps1 (Forever Mobile Companion). Sube tus capturas del móvil de tu perfil de LFL y descarga las de los demás.
# Solo guarda en tu PC las fotos de tus matches y de la gente que todavía no has visto.

$script:flFile     = Join-Path $fotos 'ForeverMobileLFL.lua'
$script:flIndex    = Join-Path $fotos 'fl_indice.json'
$script:cuentaDir  = Join-Path $env:APPDATA 'ForeverMobile'
$script:cuentaFile = Join-Path $script:cuentaDir 'cuenta.json'
# cuenta de LFL guardada con el nombre antiguo del addon: se copia al nuevo
$oldCuenta = Join-Path $env:APPDATA 'AzerothMovil\cuenta.json'
if (-not (Test-Path $script:cuentaFile) -and (Test-Path $oldCuenta)) {
  New-Item -ItemType Directory -Force -Path $script:cuentaDir | Out-Null
  Copy-Item $oldCuenta $script:cuentaFile -Force
}
$script:servFile   = Join-Path $compDir 'servidor.txt'
$script:server     = ''
$script:lastSync   = [datetime]::MinValue
$script:lastSV     = [datetime]::MinValue
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch { }

# Lector del archivo de datos guardados del addon (WTF\...\SavedVariables\ForeverMobile.lua)
$luaCode = @"
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text;
public static class LuaSV {
  public static Dictionary<string, object> Parse(string s) {
    LuaReader p = new LuaReader(s);
    Dictionary<string, object> root = new Dictionary<string, object>();
    while (true) {
      p.Ws();
      if (p.End) break;
      string name = p.Ident();
      if (name == null) break;
      if (!p.Eat('=')) break;
      root[name] = p.Value();
    }
    return root;
  }
}
public class LuaReader {
  string s; int i;
  public LuaReader(string text) { s = text; i = 0; }
  public bool End { get { return i >= s.Length; } }
  public void Ws() {
    while (i < s.Length) {
      char c = s[i];
      if (char.IsWhiteSpace(c)) { i++; continue; }
      if (c == '-' && i + 1 < s.Length && s[i + 1] == '-') { while (i < s.Length && s[i] != '\n') i++; continue; }
      break;
    }
  }
  public bool Eat(char c) { Ws(); if (i < s.Length && s[i] == c) { i++; return true; } return false; }
  public string Ident() {
    Ws();
    int st = i;
    while (i < s.Length && (char.IsLetterOrDigit(s[i]) || s[i] == '_')) i++;
    return i > st ? s.Substring(st, i - st) : null;
  }
  public object Value() {
    Ws();
    if (End) return null;
    char c = s[i];
    if (c == '{') return Table();
    if (c == '"') return Str();
    if (c == '-' || char.IsDigit(c)) return Num();
    int st = i;
    string id = Ident();
    if (id == "true") return true;
    if (id == "false") return false;
    if (i == st) i++;
    return null;
  }
  Dictionary<string, object> Table() {
    i++;
    Dictionary<string, object> d = new Dictionary<string, object>();
    int n = 1;
    while (true) {
      Ws();
      if (End) break;
      int before = i;
      if (s[i] == '}') { i++; break; }
      if (s[i] == '[') {
        i++;
        object k = Value();
        Eat(']'); Eat('=');
        object v = Value();
        d[KeyStr(k)] = v;
      } else {
        int save = i;
        string id = Ident();
        Ws();
        if (id != null && !char.IsDigit(id[0]) && i < s.Length && s[i] == '=') { i++; d[id] = Value(); }
        else { i = save; d[n.ToString(CultureInfo.InvariantCulture)] = Value(); n++; }
      }
      Ws();
      if (i < s.Length && (s[i] == ',' || s[i] == ';')) i++;
      if (i == before) i++;
    }
    return d;
  }
  static string KeyStr(object k) {
    if (k is double) return ((double)k).ToString(CultureInfo.InvariantCulture);
    return k == null ? "" : k.ToString();
  }
  string Str() {
    i++;
    StringBuilder sb = new StringBuilder();
    while (i < s.Length && s[i] != '"') {
      char c = s[i];
      if (c == '\\' && i + 1 < s.Length) {
        char e = s[i + 1];
        i += 2;
        if (e == 'n') sb.Append('\n');
        else if (e == 't') sb.Append('\t');
        else if (char.IsDigit(e)) {
          int st = i - 1, len = 1;
          while (len < 3 && i < s.Length && char.IsDigit(s[i])) { i++; len++; }
          sb.Append((char)int.Parse(s.Substring(st, len), CultureInfo.InvariantCulture));
        }
        else sb.Append(e);
        continue;
      }
      sb.Append(c);
      i++;
    }
    i++;
    return sb.ToString();
  }
  object Num() {
    int st = i;
    i++;
    while (i < s.Length && "0123456789.eE+-xXabcdefABCDEF".IndexOf(s[i]) >= 0) i++;
    double v;
    double.TryParse(s.Substring(st, i - st), NumberStyles.Float, CultureInfo.InvariantCulture, out v);
    return v;
  }
}
"@
$script:hasLua = $true
try { Add-Type -TypeDefinition $luaCode } catch { $script:hasLua = $false }

function Get-Dict($d, $k) {
  # el lector de Lua da Dictionary<string,object>: Contains solo existe a través de IDictionary
  if ($d -ne $null -and $d -is [System.Collections.IDictionary] -and ([System.Collections.IDictionary]$d).Contains($k)) { return $d[$k] }
  return $null
}
function Test-Key($d, $k) {
  return ($d -ne $null -and $d -is [System.Collections.IDictionary] -and ([System.Collections.IDictionary]$d).Contains($k))
}

function Find-SV {
  $acc = Join-Path $flavorDir 'WTF\Account'
  Get-ChildItem $acc -Directory -ErrorAction SilentlyContinue |
    ForEach-Object { Join-Path $_.FullName 'SavedVariables\ForeverMobile.lua'; Join-Path $_.FullName 'SavedVariables\AzerothMovil.lua' } |
    Where-Object { Test-Path $_ } | ForEach-Object { Get-Item $_ } |
    Sort-Object LastWriteTime -Descending | Select-Object -First 1
}

function Load-Cuenta {
  $c = @{ id = ''; clave = ''; subidas = @{}; denuncias = @(); oculto = $false }
  if (Test-Path $script:cuentaFile) {
    try {
      $j = Get-Content $script:cuentaFile -Raw -Encoding UTF8 | ConvertFrom-Json
      if ($j.id) { $c.id = [string]$j.id }
      if ($j.clave) { $c.clave = [string]$j.clave }
      if ($j.oculto) { $c.oculto = $true }
      if ($j.subidas) { foreach ($p in $j.subidas.PSObject.Properties) { $c.subidas[$p.Name] = [string]$p.Value } }
      if ($j.denuncias) { $c.denuncias = @($j.denuncias) }
    } catch { }
  }
  return $c
}
function Save-Cuenta($c) {
  New-Item -ItemType Directory -Force -Path $script:cuentaDir | Out-Null
  [IO.File]::WriteAllText($script:cuentaFile, ($c | ConvertTo-Json -Depth 5), $utf8)
}

function Api($method, $path, $body, $cuenta, $inFile) {
  $h = @{}
  if ($cuenta -and $cuenta.id) { $h['X-Id'] = $cuenta.id; $h['X-Clave'] = $cuenta.clave }
  $uri = $script:server + $path
  if ($inFile) {
    return Invoke-RestMethod -Method $method -Uri $uri -Headers $h -ContentType 'image/png' -InFile $inFile -TimeoutSec 30
  }
  if ($body -ne $null) {
    $bytes = [Text.Encoding]::UTF8.GetBytes(($body | ConvertTo-Json -Compress))
    return Invoke-RestMethod -Method $method -Uri $uri -Headers $h -ContentType 'application/json; charset=utf-8' -Body $bytes -TimeoutSec 30
  }
  return Invoke-RestMethod -Method $method -Uri $uri -Headers $h -TimeoutSec 30
}

function Ensure-Cuenta($c) {
  if (-not $c.id) {
    $r = Api 'POST' '/api/registro' $null $null
    $c.id = [string]$r.id
    $c.clave = [string]$r.clave
    Save-Cuenta $c
  }
}

# ¿Es una captura de verdad, hecha con la cámara del móvil? Devuelve el archivo o $null.
function Test-GamePhoto($id, $gallery) {
  $m = [regex]::Match([string]$id, '^WoWScrnShot_(\d{6}_\d{6})$')
  if (-not $m.Success) { return $null }
  $src = Get-ChildItem $shots -File -Filter ($id + '.*') -ErrorAction SilentlyContinue | Select-Object -First 1
  if (-not $src) { return $null }
  $dt = [datetime]::ParseExact($m.Groups[1].Value, 'MMddyy_HHmmss', $inv)
  $prev = 'WoWScrnShot_' + $dt.AddSeconds(-1).ToString('MMddyy_HHmmss', $inv)
  $ok = $false
  if ($gallery -is [System.Collections.IDictionary]) {
    foreach ($e in $gallery.Values) {
      $b = [IO.Path]::GetFileNameWithoutExtension([string](Get-Dict $e 'file'))
      if ($b -eq $id -or $b -eq $prev) { $ok = $true; break }
    }
  }
  if (-not $ok) { return $null }
  if ([math]::Abs(($src.LastWriteTime - $dt).TotalSeconds) -gt 20) { return $null }
  return $src
}

function Make-Upload($src) {
  $tmp = Join-Path $env:TEMP ('azm_' + [guid]::NewGuid().ToString('N') + '.png')
  $bytes = [IO.File]::ReadAllBytes($src.FullName)
  $ms  = New-Object IO.MemoryStream(,$bytes)
  $img = [Drawing.Image]::FromStream($ms)
  try {
    $bmp = Crop-To $img 384 384
    $b24 = $bmp.Clone((New-Object Drawing.Rectangle(0, 0, 384, 384)), [Drawing.Imaging.PixelFormat]::Format24bppRgb)
    $b24.Save($tmp, [Drawing.Imaging.ImageFormat]::Png)
    $b24.Dispose(); $bmp.Dispose()
  } finally {
    $img.Dispose(); $ms.Dispose()
  }
  return $tmp
}

function Load-Index {
  $r = @{}
  if (Test-Path $script:flIndex) {
    try {
      $j = Get-Content $script:flIndex -Raw -Encoding UTF8 | ConvertFrom-Json
      foreach ($p in $j.PSObject.Properties) {
        $f = @{}
        if ($p.Value.fotos) { foreach ($q in $p.Value.fotos.PSObject.Properties) { $f[$q.Name] = [int]$q.Value } }
        $r[$p.Name] = @{ nombre = [string]$p.Value.nombre; fotos = $f }
      }
    } catch { }
  }
  return $r
}

function Write-LFLLua($keep, $c) {
  $sb = New-Object Text.StringBuilder
  [void]$sb.AppendLine('-- Generado por el revelador de Forever Mobile. No editar.')
  [void]$sb.AppendLine('ForeverMobile_Cuenta = { id = "' + ([string]$c.id -replace '[^a-f0-9]', '') + '" }')
  [void]$sb.AppendLine('ForeverMobile_LFL = {')
  foreach ($kid in $keep.Keys) {
    $e = $keep[$kid]
    $n = ([string]$e.nombre) -replace '[\\"\r\n]', ''
    $fs = ($e.fotos.Keys | ForEach-Object { '[' + $_ + '] = ' + $e.fotos[$_] }) -join ', '
    [void]$sb.AppendLine('  ["' + $kid + '"] = { nombre = "' + $n + '", fotos = { ' + $fs + ' } },')
  }
  [void]$sb.AppendLine('}')
  [IO.File]::WriteAllText($script:flFile, $sb.ToString(), $utf8)
}

function Sync-LFL {
  if (-not $script:hasLua) { Write-CompLog 'LFL: no se pudo preparar el lector de datos del addon'; return }
  if (-not (Test-Path $script:servFile)) { return }
  $script:server = ([string](Get-Content $script:servFile -TotalCount 1 -Encoding UTF8)).Trim().TrimEnd('/')
  if ($script:server -notmatch '^https://') { return }

  $svf = Find-SV
  if (-not $svf) { Write-CompLog 'LFL: no encuentro los datos guardados del addon (WTF\Account\...\ForeverMobile.lua)'; return }
  $root = [LuaSV]::Parse([IO.File]::ReadAllText($svf.FullName, [Text.Encoding]::UTF8))
  $db = Get-Dict $root 'ForeverMobileDB'
  if (-not $db) { $db = Get-Dict $root 'AzerothMovilDB' }   # datos aún con el nombre antiguo
  $me = Get-Dict $db 'me'
  if (-not $me) { return }
  $prof = Get-Dict $db 'profile'
  $fd   = Get-Dict $db 'flechazo'
  $gal  = Get-Dict $db 'gallery'
  $name    = [string](Get-Dict $me 'name')
  $region  = [string](Get-Dict $me 'region')
  $faction = [string](Get-Dict $me 'faction')
  $c = Load-Cuenta
  $published = ((Get-Dict $prof 'published') -eq $true) -and ((Get-Dict $prof 'adult') -eq $true)

  # 1) subir tus fotos (solo capturas del juego hechas con la cámara del móvil)
  if ($published) {
    Ensure-Cuenta $c
    $want = @{}; $wantIds = @{}
    $av = [string](Get-Dict $prof 'avatar')
    if ($av) { $s = Test-GamePhoto $av $gal; if ($s) { $want['0'] = $s; $wantIds['0'] = $av } }
    $photos = Get-Dict $prof 'photos'
    $k = 0
    for ($i = 1; $i -le 3; $i++) {
      $fid = [string](Get-Dict $photos ([string]$i))
      if ($fid) {
        $s = Test-GamePhoto $fid $gal
        if ($s) { $k++; $want[[string]$k] = $s; $wantIds[[string]$k] = $fid }
      }
    }
    foreach ($i in @($want.Keys)) {
      if ($c.subidas[$i] -ne $wantIds[$i]) {
        $tmp = Make-Upload $want[$i]
        try {
          Api 'PUT' ('/api/foto/' + $i) $null $c $tmp | Out-Null
          $c.subidas[$i] = $wantIds[$i]
          Save-Cuenta $c
        } finally { Remove-Item $tmp -ErrorAction SilentlyContinue }
      }
    }
    foreach ($i in @($c.subidas.Keys)) {
      if (-not $want.ContainsKey($i)) {
        Api 'DELETE' ('/api/foto/' + $i) $null $c | Out-Null
        $c.subidas.Remove($i)
        Save-Cuenta $c
      }
    }
    Api 'PUT' '/api/perfil' @{ nombre = $name; region = $region; faccion = $faction; visible = $true } $c | Out-Null
    if ($c.oculto) { $c.oculto = $false; Save-Cuenta $c }
  } elseif ($c.id -and -not $c.oculto) {
    Api 'DELETE' '/api/perfil' $null $c | Out-Null
    $c.subidas = @{}; $c.oculto = $true
    Save-Cuenta $c
  }

  # 2) denuncias hechas desde el móvil
  $reports = Get-Dict $fd 'reports'
  if ($reports -is [System.Collections.IDictionary]) {
    foreach ($rn in @($reports.Keys)) {
      if ($c.denuncias -contains $rn) { continue }
      $r = $reports[$rn]
      $tok = [string](Get-Dict $r 'token')
      if ($tok -match '^[a-f0-9]{16}$') {
        Ensure-Cuenta $c
        try { Api 'POST' '/api/denuncia' @{ id = $tok; motivo = [string](Get-Dict $r 'motivo') } $c | Out-Null } catch { }
      }
      $c.denuncias = @($c.denuncias) + $rn
      Save-Cuenta $c
    }
  }

  # 3) descargar: tus matches y la gente que aún no has visto. El resto se borra.
  if (-not ($region -and $faction)) { return }
  $list = Api 'GET' ('/api/lista?region=' + $region + '&faccion=' + $faction) $null $null
  $likes   = Get-Dict $fd 'likes'
  $nopes   = Get-Dict $fd 'nopes'
  $matched = Get-Dict $fd 'matches'
  $blocked = Get-Dict $fd 'blocked'
  $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
  $index = Load-Index
  $keep = @{}
  $downloads = 0
  foreach ($p in @($list.perfiles)) {
    $fid = [string]$p.id
    $pn  = [string]$p.nombre
    if ($fid -eq $c.id -or $fid -notmatch '^[a-f0-9]{16}$') { continue }
    $isMatch = Test-Key $matched $pn
    $decided = (Test-Key $blocked $pn) -or (Test-Key $reports $pn) -or ((Test-Key $likes $pn) -and -not $isMatch)
    if ((Test-Key $nopes $pn) -and ($now - [double]$nopes[$pn]) -lt 7 * 86400) { $decided = $true }
    if ($decided) { continue }
    $entry = @{ nombre = $pn; fotos = @{} }
    $have = $null
    if ($index.ContainsKey($fid)) { $have = $index[$fid].fotos }
    foreach ($fp in $p.fotos.PSObject.Properties) {
      $i = $fp.Name
      if ($i -notmatch '^[0-3]$') { continue }
      $ver = [int]$fp.Value
      $file = Join-Path $fotos ('fl_' + $fid + '_' + $i + '.png')
      if ((Test-Path $file) -and $have -and $have[$i] -eq $ver) { $entry.fotos[$i] = $ver; continue }
      if ($downloads -ge 150) { continue }
      try {
        Invoke-WebRequest -Uri ($script:server + '/foto/' + $fid + '/' + $i + '.png') -OutFile $file -UseBasicParsing -TimeoutSec 30
        $downloads++
        $entry.fotos[$i] = $ver
      } catch { }
    }
    $keep[$fid] = $entry
  }
  # matches que ya no están en la lista (inactivos): se conserva lo que ya tenías
  foreach ($fid in @($index.Keys)) {
    if (-not $keep.ContainsKey($fid) -and (Test-Key $matched $index[$fid].nombre)) { $keep[$fid] = $index[$fid] }
  }
  # borrar todo lo demás (paso, me gusta sin match, bloqueos, denuncias, perfiles retirados)
  foreach ($f in (Get-ChildItem $fotos -Filter 'fl_*.png' -ErrorAction SilentlyContinue)) {
    $m = [regex]::Match($f.Name, '^fl_([a-f0-9]{16})_(\d)\.png$')
    if (-not $m.Success) { continue }
    $k1 = $m.Groups[1].Value; $k2 = $m.Groups[2].Value
    if (-not ($keep.ContainsKey($k1) -and $keep[$k1].fotos.ContainsKey($k2))) { Remove-Item $f.FullName -ErrorAction SilentlyContinue }
  }
  [IO.File]::WriteAllText($script:flIndex, ($keep | ConvertTo-Json -Depth 5), $utf8)
  Write-LFLLua $keep $c
  if ($downloads -gt 0 -or -not $script:lflLogged) {
    Write-CompLog ('LFL: ' + $keep.Count + ' perfiles guardados, ' + $downloads + ' fotos nuevas' + $(if ($published) { ', tu perfil está subido' } else { '' }))
    $script:lflLogged = $true
  }
}

# Se llama en cada vuelta del revelador: sincroniza cada 5 minutos o cuando el juego guarda datos
function Step-LFL {
  $svf = $null
  try { $svf = Find-SV } catch { }
  $svTime = if ($svf) { $svf.LastWriteTime } else { [datetime]::MinValue }
  if (((Get-Date) - $script:lastSync).TotalMinutes -ge 5 -or $svTime -ne $script:lastSV) {
    $script:lastSync = Get-Date
    $script:lastSV = $svTime
    try { Sync-LFL } catch { Write-CompLog ('LFL: ' + $_.Exception.Message + ' (línea ' + $_.InvocationInfo.ScriptLineNumber + ')') }
  }
}
