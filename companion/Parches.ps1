# Forever Mobile Companion - parches de WoW Forever
# Cada 30 minutos lee en los foros oficiales de Blizzard los últimos hilos de hotfixes y notas de
# WoW Forever y los guarda en fotos\ForeverMobileParches.lua para la app "Parches" del móvil.
# Solo lee de us.forums.blizzard.com (los foros son Discourse y dan cada hilo en JSON).

$script:pForum    = 'https://us.forums.blizzard.com/en/wow'
$script:pKnown    = @(2403040)            # hilo de hotfixes de Forever conocido, por si la búsqueda falla
$script:pLast     = [datetime]::MinValue
$script:pEvery    = [TimeSpan]::FromMinutes(30)
$script:pHash     = ''
$script:pUtf8     = New-Object System.Text.UTF8Encoding($false)

function Get-ForumJson($path) {
  $u = $script:pForum + $path
  return Invoke-RestMethod -Uri $u -Headers @{ 'User-Agent' = 'ForeverMobile-Companion'; 'Accept' = 'application/json' } -TimeoutSec 30
}

# HTML de un mensaje del foro -> texto con "## " delante de los títulos y "• " en las listas
function Convert-HtmlToText([string]$html) {
  $t = $html -replace '\r?\n', ' '
  $t = $t -replace '(?i)<h[1-6][^>]*>', "`n## " -replace '(?i)</h[1-6]>', "`n"
  $t = $t -replace '(?i)<li[^>]*>', "`n• " -replace '(?i)</li>', ''
  $t = $t -replace '(?i)<br\s*/?>', "`n" -replace '(?i)</p>|</div>|</ul>|</ol>|</blockquote>', "`n"
  $t = $t -replace '<[^>]+>', ''
  $t = [System.Net.WebUtility]::HtmlDecode($t)
  $t = $t -replace '[ \t]+', ' '
  $t = ($t -split "`n" | ForEach-Object { $_.Trim() }) -join "`n"
  $t = $t -replace "`n{3,}", "`n`n"
  return $t.Trim()
}

function Find-ForeverTopics {
  $ids = New-Object System.Collections.Generic.List[int]
  foreach ($q in @('"Forever Hotfixes"', '"WoW Forever" Development Notes', '"WoW Forever" Patch Notes')) {
    try {
      $r = Get-ForumJson ('/search.json?q=' + [Uri]::EscapeDataString($q + ' order:latest'))
      foreach ($tp in @($r.topics)) {
        $title = [string]$tp.title
        if ($title -match 'Forever' -and $title -match 'Hotfix|Development Notes|Patch Notes|Notas|Correcciones') {
          if (-not $ids.Contains([int]$tp.id)) { $ids.Add([int]$tp.id) }
        }
      }
    } catch { }
  }
  foreach ($k in $script:pKnown) { if (-not $ids.Contains($k)) { $ids.Add($k) } }
  return $ids
}

function LuaLong([string]$s) {
  # cadena larga de Lua [==[ ... ]==] sin que el texto pueda cerrarla
  return '[==[' + ($s -replace '\]==\]', '] ==]') + ']==]'
}

function Update-Parches($addonDir) {
  $items = @()
  foreach ($id in (Find-ForeverTopics | Select-Object -First 8)) {
    try {
      $tp = Get-ForumJson ('/t/' + $id + '.json')
      $post = @($tp.post_stream.posts)[0]
      if (-not $post) { continue }
      $text = Convert-HtmlToText ([string]$post.cooked)
      if ($text.Length -gt 24000) { $text = $text.Substring(0, 24000) + "`n`n(...)" }
      $when = [string]$tp.last_posted_at
      if (-not $when) { $when = [string]$post.updated_at }
      $items += [pscustomobject]@{
        id = [int]$id; title = [string]$tp.title; text = $text
        date = if ($when.Length -ge 10) { $when.Substring(0, 10) } else { '' }
        stamp = $when
        url = $script:pForum + '/t/' + $id
      }
    } catch { Write-CompLog ('Parches: hilo ' + $id + ': ' + $_.Exception.Message) }
  }
  if ($items.Count -eq 0) { return }
  $items = @($items | Sort-Object stamp -Descending | Select-Object -First 6)
  $sb = New-Object Text.StringBuilder
  [void]$sb.AppendLine('-- Generado por el revelador de Forever Mobile. No editar.')
  [void]$sb.AppendLine('ForeverMobile_Parches = { at = ' + [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() + ', list = {')
  foreach ($it in $items) {
    [void]$sb.AppendLine('  { id = ' + $it.id + ', stamp = "' + ($it.stamp -replace '[^0-9TZ:.\-]', '') + '", date = "' + ($it.date -replace '[^0-9\-]', '') +
      '", url = "' + ($it.url -replace '[^A-Za-z0-9:/._\-]', '') + '",')
    [void]$sb.AppendLine('    title = ' + (LuaLong $it.title) + ',')
    [void]$sb.AppendLine('    text = ' + (LuaLong $it.text) + ' },')
  }
  [void]$sb.AppendLine('} }')
  $content = $sb.ToString()
  # solo se escribe si ha cambiado algo (sin contar la hora de consulta)
  $sha = [Security.Cryptography.SHA256]::Create()
  $h = [BitConverter]::ToString($sha.ComputeHash($script:pUtf8.GetBytes(($content -replace 'at = \d+', '')))).Replace('-', '')
  $file = Join-Path (Join-Path $addonDir 'fotos') 'ForeverMobileParches.lua'
  if ($h -eq $script:pHash -and (Test-Path $file)) { return }
  [IO.File]::WriteAllText($file, $content, $script:pUtf8)
  $script:pHash = $h
  Write-CompLog ('Parches: ' + $items.Count + ' hilos guardados (último: ' + $items[0].title + ')')
}

# Se llama en cada vuelta del revelador
function Step-Parches($addonDir) {
  if (((Get-Date) - $script:pLast) -lt $script:pEvery) { return }
  $script:pLast = Get-Date
  try { Update-Parches $addonDir } catch { Write-CompLog ('Parches: ' + $_.Exception.Message) }
}
