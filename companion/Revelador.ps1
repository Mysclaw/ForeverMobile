# Forever Mobile Companion - revelador de fotos
# Prepara tus capturas de WoW y tus imágenes (carpeta "imagenes") para que el móvil pueda mostrarlas,
# sincroniza las fotos reales de LFL y se mantiene actualizado solo. Funciona oculto en segundo plano.

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

# solo una copia funcionando a la vez
$created = $false
$mutex = New-Object System.Threading.Mutex($true, 'Local\ForeverMobileRevelador', [ref]$created)
if (-not $created) {
  Write-Host ''
  Write-Host '  El revelador ya está funcionando en segundo plano. No hace falta abrirlo otra vez.' -ForegroundColor Green
  Write-Host ''
  exit
}

$compDir = Split-Path -Parent $MyInvocation.MyCommand.Path
. (Join-Path $compDir 'Comun.ps1')
. (Join-Path $compDir 'Actualizar.ps1')

function Restart-Companion {
  # suelta el candado para que el Companion nuevo pueda arrancar, lo arranca y se cierra
  try { $mutex.ReleaseMutex(); $mutex.Dispose() } catch { }
  Start-Process (Join-Path $env:WINDIR 'System32\wscript.exe') -ArgumentList ('"' + (Join-Path $compDir 'ReveladorOculto.vbs') + '"')
  exit
}

# Esperamos a que el addon esté instalado (mientras, solo se buscan actualizaciones)
$addonDir = Find-AddonDir
while (-not $addonDir) {
  if (Step-Update $null) { Restart-Companion }
  Start-Sleep -Seconds 60
  $addonDir = Find-AddonDir
}
Write-CompLog ('Companion ' + $script:compVersion + ' en marcha. Addon: ' + $addonDir)
if (Step-Update $addonDir -Force) { Restart-Companion }

$fotos     = Join-Path $addonDir 'fotos'
$imgs      = Join-Path $compDir 'imagenes'
$datos     = Join-Path $fotos 'ForeverMobileDatos.lua'
$flavorDir = (Resolve-Path (Join-Path $addonDir '..\..\..')).Path
$shots     = Join-Path $flavorDir 'Screenshots'

if (-not (Test-Path $shots)) {
  $root = Split-Path -Parent $flavorDir
  $cand = Get-ChildItem $root -Directory -ErrorAction SilentlyContinue |
          ForEach-Object { Join-Path $_.FullName 'Screenshots' } |
          Where-Object { Test-Path $_ } | Select-Object -First 1
  if ($cand) { $shots = $cand }
}
foreach ($d in @($shots, $fotos, $imgs)) { New-Item -ItemType Directory -Force -Path $d | Out-Null }

Write-Host ''
Write-Host '  Revelador de fotos de Forever Mobile' -ForegroundColor Green
Write-Host "  Capturas:  $shots"
Write-Host "  Imágenes:  $imgs"
Write-Host "  Destino:   $fotos"
Write-Host ''

# Codificador de "pixel art" mejorado: 64x64, paleta propia de 64 colores (median cut) y tramado Floyd-Steinberg
$csCode = @"
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Text;
public static class AMPix {
  const string A = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
  public static string Encode(Bitmap b) {
    int W = b.Width, H = b.Height, n = W * H;
    double[,] px = new double[n, 3];
    int[] lum = new int[256];
    for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) {
      Color c = b.GetPixel(x, y); int i = y * W + x;
      px[i, 0] = c.R; px[i, 1] = c.G; px[i, 2] = c.B;
      lum[(c.R * 3 + c.G * 6 + c.B) / 10]++;
    }
    // ajuste de luz suave (las capturas de WoW suelen ser oscuras)
    int lo = 0, hi = 255, acc = 0;
    for (int v = 0; v < 256; v++) { acc += lum[v]; if (acc > n / 100) { lo = v; break; } }
    acc = 0;
    for (int v = 255; v >= 0; v--) { acc += lum[v]; if (acc > n / 100) { hi = v; break; } }
    if (hi - lo > 20) {
      for (int i = 0; i < n; i++) for (int ch = 0; ch < 3; ch++) {
        double s = (px[i, ch] - lo) * 255.0 / (hi - lo);
        if (s < 0) s = 0; if (s > 255) s = 255;
        px[i, ch] = px[i, ch] * 0.6 + s * 0.4;
      }
    }
    // paleta: median cut
    List<List<int>> boxes = new List<List<int>>();
    List<int> all = new List<int>(); for (int i = 0; i < n; i++) all.Add(i);
    boxes.Add(all);
    while (boxes.Count < 64) {
      int best = -1, bestCh = 0; double bestScore = 0;
      for (int k = 0; k < boxes.Count; k++) {
        List<int> bx = boxes[k]; if (bx.Count < 2) continue;
        for (int ch = 0; ch < 3; ch++) {
          double mn = 999, mx = -1;
          foreach (int i in bx) { double v = px[i, ch]; if (v < mn) mn = v; if (v > mx) mx = v; }
          double score = (mx - mn) * Math.Sqrt(bx.Count);
          if (score > bestScore) { bestScore = score; best = k; bestCh = ch; }
        }
      }
      if (best < 0) break;
      List<int> box = boxes[best]; int chs = bestCh;
      box.Sort((p, q) => px[p, chs].CompareTo(px[q, chs]));
      int mid = box.Count / 2;
      boxes[best] = box.GetRange(0, mid);
      boxes.Add(box.GetRange(mid, box.Count - mid));
    }
    int[,] pal = new int[64, 3];
    for (int k = 0; k < boxes.Count; k++) {
      double r = 0, g = 0, bl = 0;
      foreach (int i in boxes[k]) { r += px[i, 0]; g += px[i, 1]; bl += px[i, 2]; }
      int cnt = Math.Max(1, boxes[k].Count);
      pal[k, 0] = (int)Math.Round(r / cnt); pal[k, 1] = (int)Math.Round(g / cnt); pal[k, 2] = (int)Math.Round(bl / cnt);
    }
    int K = boxes.Count;
    // tramado Floyd-Steinberg
    int[] idx = new int[n];
    for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) {
      int i = y * W + x;
      double r = Clamp(px[i, 0]), g = Clamp(px[i, 1]), bl = Clamp(px[i, 2]);
      int bestK = 0; double bestD = double.MaxValue;
      for (int k = 0; k < K; k++) {
        double dr = r - pal[k, 0], dg = g - pal[k, 1], db = bl - pal[k, 2];
        double d = dr * dr * 0.3 + dg * dg * 0.59 + db * db * 0.11;
        if (d < bestD) { bestD = d; bestK = k; }
      }
      idx[i] = bestK;
      double er = r - pal[bestK, 0], eg = g - pal[bestK, 1], eb = bl - pal[bestK, 2];
      Spread(px, W, H, x + 1, y, er, eg, eb, 7.0 / 16);
      Spread(px, W, H, x - 1, y + 1, er, eg, eb, 3.0 / 16);
      Spread(px, W, H, x, y + 1, er, eg, eb, 5.0 / 16);
      Spread(px, W, H, x + 1, y + 1, er, eg, eb, 1.0 / 16);
    }
    StringBuilder sb = new StringBuilder("!");
    for (int k = 0; k < 64; k++) {
      int v = (pal[k, 0] << 16) | (pal[k, 1] << 8) | pal[k, 2];
      sb.Append(A[(v >> 18) & 63]); sb.Append(A[(v >> 12) & 63]); sb.Append(A[(v >> 6) & 63]); sb.Append(A[v & 63]);
    }
    for (int i = 0; i < n; i++) sb.Append(A[idx[i]]);
    return sb.ToString();
  }
  static double Clamp(double v) { return v < 0 ? 0 : (v > 255 ? 255 : v); }
  static void Spread(double[,] px, int W, int H, int x, int y, double er, double eg, double eb, double f) {
    if (x < 0 || x >= W || y >= H) return;
    int i = y * W + x;
    px[i, 0] += er * f; px[i, 1] += eg * f; px[i, 2] += eb * f;
  }
}
"@
$script:hasAMPix = $true
try { Add-Type -TypeDefinition $csCode -ReferencedAssemblies System.Drawing } catch { $script:hasAMPix = $false }

$inv   = [Globalization.CultureInfo]::InvariantCulture
$alpha = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
$utf8  = New-Object Text.UTF8Encoding($false)

function Crop-To($img, [int]$W, [int]$H) {
  $sw = $img.Width; $sh = $img.Height; $target = $W / $H
  if (($sw / $sh) -gt $target) { $ch = $sh; $cw = [int]($sh * $target) } else { $cw = $sw; $ch = [int]($sw / $target) }
  $cx = [int](($sw - $cw) / 2); $cy = [int](($sh - $ch) / 2)
  $bmp = New-Object Drawing.Bitmap($W, $H)
  $g = [Drawing.Graphics]::FromImage($bmp)
  $g.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
  $g.DrawImage($img, (New-Object Drawing.Rectangle(0, 0, $W, $H)), (New-Object Drawing.Rectangle($cx, $cy, $cw, $ch)), [Drawing.GraphicsUnit]::Pixel)
  $g.Dispose()
  return $bmp
}

function Save-Crop($img, [int]$W, [int]$H, $out) {
  $bmp = Crop-To $img $W $H
  $bmp.Save($out, [Drawing.Imaging.ImageFormat]::Png)
  $bmp.Dispose()
}

# 64x64 con paleta propia: la versión que viaja a otros jugadores
# (si no se pudo compilar el codificador, se usa el formato antiguo de 32x32)
function Get-Pixels($img) {
  if ($script:hasAMPix) {
    $bmp = Crop-To $img 64 64
    try { return [AMPix]::Encode($bmp) } finally { $bmp.Dispose() }
  }
  $bmp = Crop-To $img 32 32
  $sb = New-Object Text.StringBuilder
  for ($y = 0; $y -lt 32; $y++) {
    for ($x = 0; $x -lt 32; $x++) {
      $c = $bmp.GetPixel($x, $y)
      $r = $c.R -shr 4; $gg = $c.G -shr 4; $b = $c.B -shr 4
      [void]$sb.Append($alpha[($r -shl 2) -bor ($gg -shr 2)]); [void]$sb.Append($alpha[(($gg -band 3) -shl 4) -bor $b])
    }
  }
  $bmp.Dispose()
  return $sb.ToString()
}

function Get-ImageId($file) {
  $n = [IO.Path]::GetFileNameWithoutExtension($file.Name)
  $n = $n -replace '[^A-Za-z0-9_]', '_'
  if ($n.Length -gt 40) { $n = $n.Substring(0, 40) }
  return 'img_' + $n
}

function Convert-Source($file, $id, $tipo) {
  $pxf = Join-Path $fotos ($id + '.p64')
  if (Test-Path $pxf) { return $false }
  $bytes = [IO.File]::ReadAllBytes($file.FullName)
  $ms  = New-Object IO.MemoryStream(,$bytes)
  $img = [Drawing.Image]::FromStream($ms)
  try {
    $main = Join-Path $fotos ($id + '.png')
    Save-Crop $img 512 256 $main
    Save-Crop $img 256 512 (Join-Path $fotos ($id + '_v.png'))
    Save-Crop $img 128 128 (Join-Path $fotos ($id + '_a.png'))
    $px = Get-Pixels $img
  } finally {
    $img.Dispose(); $ms.Dispose()
  }
  [IO.File]::WriteAllText($pxf, ($tipo + '|' + $file.LastWriteTime.ToString('yyyyMMddHHmmss', $inv) + '|' + $px), $utf8)

  # el addon apunta la hora justo antes de la captura: copia con un segundo menos por si el archivo salió un segundo después
  if ($id -match '^WoWScrnShot_(\d{6}_\d{6})$') {
    $dt = [datetime]::ParseExact($matches[1], 'MMddyy_HHmmss', $inv)
    $prev = Join-Path $fotos ('WoWScrnShot_' + $dt.AddSeconds(-1).ToString('MMddyy_HHmmss', $inv) + '.png')
    if (-not (Test-Path $prev)) { Copy-Item $main $prev }
  }
  Write-Host ("  Revelada: " + $file.Name) -ForegroundColor Cyan
  return $true
}

# Lista que lee el addon al recargar (/reload o "Revelar")
function Write-Datos {
  $rows = @()
  foreach ($f in (Get-ChildItem $fotos -Filter '*.p64' -ErrorAction SilentlyContinue)) {
    $parts = ([IO.File]::ReadAllText($f.FullName)).Split('|')
    if ($parts.Count -lt 3) { continue }
    $rows += [pscustomobject]@{ Id = [IO.Path]::GetFileNameWithoutExtension($f.Name); Tipo = $parts[0]; Fecha = $parts[1]; Px = $parts[2] }
  }
  $rows = $rows | Sort-Object Fecha -Descending | Select-Object -First 200
  $sb = New-Object Text.StringBuilder
  [void]$sb.AppendLine('-- Generado por el revelador de Forever Mobile. No editar.')
  [void]$sb.AppendLine('ForeverMobile_Imagenes = {')
  foreach ($r in $rows) {
    [void]$sb.AppendLine('  { id = "' + $r.Id + '", tipo = "' + $r.Tipo + '", fecha = "' + $r.Fecha + '", px = "' + $r.Px + '" },')
  }
  [void]$sb.AppendLine('}')
  [void]$sb.AppendLine('ForeverMobile_Companion = { version = "' + ($script:compVersion -replace '[^0-9.]', '') + '" }')
  New-Item -ItemType Directory -Force -Path $fotos | Out-Null
  [IO.File]::WriteAllText($datos, $sb.ToString(), $utf8)
}

# ¿El archivo de datos es nuestro? (al actualizar el addon vuelve a venir vacío)
function Test-DatosOk {
  try { return ((Get-Content $datos -TotalCount 1 -Encoding UTF8) -like '-- Generado por el revelador*') } catch { return $false }
}

Write-Datos

# LFL: fotos reales a través del servidor (si servidor.txt tiene la dirección)
$script:hasSync = $false
try { . (Join-Path $compDir 'LFLSync.ps1'); $script:hasSync = $true } catch { }

# Parches de WoW Forever (foros oficiales de Blizzard) para la app Parches
$script:hasParches = $false
try { . (Join-Path $compDir 'Parches.ps1'); $script:hasParches = $true } catch { }

while ($true) {
  if (Step-Update $addonDir) { Restart-Companion }
  if (-not (Test-AddonDir $addonDir)) {
    # el addon se está actualizando o se ha quitado: esperamos
    Start-Sleep -Seconds 10
    $d = Find-AddonDir
    if ($d) { $addonDir = $d; $fotos = Join-Path $addonDir 'fotos'; $datos = Join-Path $fotos 'ForeverMobileDatos.lua' }
    continue
  }
  New-Item -ItemType Directory -Force -Path $fotos | Out-Null
  $changed = -not (Test-DatosOk)
  $limit = (Get-Date).AddSeconds(-1)

  $files = Get-ChildItem $shots -File -ErrorAction SilentlyContinue |
    Where-Object { $_.Extension -match '^\.(jpg|jpeg|png)$' -and $_.LastWriteTime -lt $limit } |
    Sort-Object LastWriteTime -Descending | Select-Object -First 150
  foreach ($f in $files) {
    try { if (Convert-Source $f ([IO.Path]::GetFileNameWithoutExtension($f.Name)) 'captura') { $changed = $true } } catch { }
  }

  $files = Get-ChildItem $imgs -File -ErrorAction SilentlyContinue |
    Where-Object { $_.Extension -match '^\.(jpg|jpeg|png|bmp|gif)$' -and $_.LastWriteTime -lt $limit }
  foreach ($f in $files) {
    try { if (Convert-Source $f (Get-ImageId $f) 'imagen') { $changed = $true } } catch { }
  }

  if ($changed) { try { Write-Datos } catch { } }
  if ($script:hasSync) { Step-LFL }
  if ($script:hasParches) { Step-Parches $addonDir }
  Start-Sleep -Seconds 2
}
