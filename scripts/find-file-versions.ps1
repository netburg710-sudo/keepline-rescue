<#
Finds earlier versions of a file in Claude Code's local data (session transcripts and
the /rewind backups in file-history) and saves them to a new folder. Only reads that
data. Never changes the project, never overwrites a file, never uses the network.
Works in Windows PowerShell 5.1 and later.
#>
param(
  [Parameter(Mandatory = $true)][string]$Name,
  [string]$Out,
  [string]$Transcripts
)
$ErrorActionPreference = 'Stop'
if (-not $Transcripts) {
  $base = $env:CLAUDE_CONFIG_DIR
  if (-not $base) { $base = Join-Path $HOME '.claude' }
  $Transcripts = Join-Path $base 'projects'
}
if (-not (Test-Path -LiteralPath $Transcripts)) { Write-Output "No transcripts folder at $Transcripts"; exit 1 }
$Transcripts = (Resolve-Path -LiteralPath $Transcripts).ProviderPath
$history = Join-Path (Split-Path -Parent $Transcripts) 'file-history'

# "./src/a.ts" and "..\a.ts" match by their ending; ".env" stays ".env"; "/c/x" is Git Bash for "C:/x"
$want = $Name.Replace('\', '/') -replace '^(\.{1,2}/)+', '' -replace '^/([A-Za-z])/', '$1:/'
$leaf = ($want -split '/')[-1]
if (-not $leaf) { Write-Output "Give a file name, not a folder: $Name"; exit 1 }
$found = New-Object System.Collections.ArrayList
$seen = New-Object 'System.Collections.Generic.Dictionary[string,object]' ([StringComparer]::Ordinal)
$lastEdit = @{}
$bad = 0

function Test-Match([string]$path) {
  if (-not $path) { return $false }
  $p = $path.Replace('\', '/')
  return ($p -ieq $want) -or $p.EndsWith('/' + $want.TrimStart('/'), [StringComparison]::OrdinalIgnoreCase)
}
function Get-Time($value) {
  try {
    if ($value -is [datetime]) { return $value.ToUniversalTime() }
    return ([datetimeoffset]::Parse([string]$value, [Globalization.CultureInfo]::InvariantCulture)).UtcDateTime
  } catch { return [datetime]::MinValue }
}
# The same content seen again moves to its latest time, so "newest first" stays true.
function Add-Item([string]$key, [datetime]$time, [string]$path, [string]$kind, [bool]$whole, [string]$text, [string]$source) {
  $script:seq++
  $old = $null
  if ($seen.TryGetValue($key, [ref]$old)) {
    if ($time -ge $old.Time) { $old.Time = $time; $old.Seq = $script:seq; $old.Kind = $kind }
    return
  }
  $item = [pscustomobject]@{ Time = $time; Seq = $script:seq; Path = $path; Kind = $kind; Whole = $whole; Text = $text; Source = $source }
  $seen[$key] = $item
  [void]$found.Add($item)
}
function Add-Version([datetime]$time, [string]$path, [string]$text, [string]$kind, [bool]$whole) {
  if ([string]::IsNullOrEmpty($text)) { return }
  $saved = $kind -ne 'not-saved'
  Add-Item ("text|$($path.Replace('\', '/').ToLowerInvariant())|$whole|$saved|$text") $time $path $kind $whole $text ''
}
function Add-Backup([string]$session, [string]$tracked, $backup) {
  if (-not $backup -or -not $backup.backupFileName) { return }
  $path = $tracked
  if ($backup.realParentDir) { $path = Join-Path $backup.realParentDir (Split-Path -Leaf $tracked) }
  if (-not ((Test-Match $path) -or (Test-Match $tracked))) { return }
  $source = Join-Path (Join-Path $history $session) $backup.backupFileName
  if (-not (Test-Path -LiteralPath $source -PathType Leaf) -or (Get-Item -LiteralPath $source -Force).Length -eq 0) { return }
  Add-Item "backup|$source" (Get-Time $backup.backupTime) $path 'backup' $true '' $source
}

$seq = 0
foreach ($file in Get-ChildItem -LiteralPath $Transcripts -Recurse -File | Where-Object { $_.Name -like '*.jsonl*' }) {
  $stream = $null; $reader = $null
  $session = $file.Name -replace '\.jsonl.*$', ''
  $pending = @{}   # Write calls whose result has not been read yet
  try {
    $stream = New-Object IO.FileStream($file.FullName, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]'ReadWrite, Delete')
    $reader = New-Object IO.StreamReader($stream, [Text.Encoding]::UTF8)
    while ($null -ne ($line = $reader.ReadLine())) {
      $use = $line.IndexOf($leaf, [StringComparison]::OrdinalIgnoreCase) -ge 0
      if (-not $use) { foreach ($id in $pending.Keys) { if ($line.Contains($id)) { $use = $true; break } } }
      if (-not $use) { continue }
      try { $d = $line | ConvertFrom-Json } catch { $bad++; continue }
      if ($d.type -eq 'file-history-snapshot' -and $d.snapshot.trackedFileBackups) {
        foreach ($p in $d.snapshot.trackedFileBackups.PSObject.Properties) { Add-Backup $session $p.Name $p.Value }
        continue
      }
      if ($d.type -eq 'file-history-delta') { Add-Backup $session $d.trackingPath $d.backup; continue }
      $time = Get-Time $d.timestamp
      if ($d.message -and $d.message.content -is [array]) {
        foreach ($b in $d.message.content) {
          if ($b.type -eq 'tool_use' -and $b.name -eq 'Write' -and $b.id -and (Test-Match $b.input.file_path)) {
            $pending[[string]$b.id] = [pscustomobject]@{ Time = $time; Path = $b.input.file_path; Text = $b.input.content }
          }
          if ($b.type -eq 'tool_result' -and $b.tool_use_id -and $pending.ContainsKey([string]$b.tool_use_id)) {
            $w = $pending[[string]$b.tool_use_id]
            $pending.Remove([string]$b.tool_use_id)
            # A refused or failed Write is in the log too, but was never on disk
            $kind = 'written'; if ($b.is_error) { $kind = 'not-saved' }
            Add-Version $time $w.Path $w.Text $kind $true
          }
        }
      }
      $r = $d.toolUseResult
      if ($r -is [pscustomobject]) {
        if ($r.file -and (Test-Match $r.file.filePath)) {
          $whole = ($r.file.startLine -le 1) -and ($r.file.numLines -ge $r.file.totalLines)
          Add-Version $time $r.file.filePath $r.file.content 'read' $whole
        }
        if (Test-Match $r.filePath) {
          if ($r.originalFile) {
            Add-Version $time $r.filePath $r.originalFile 'before-edit' $true
            if ($r.oldString) {
              $at = $r.originalFile.IndexOf([string]$r.oldString, [StringComparison]::Ordinal)
              if ($at -ge 0) {
                if ($r.replaceAll) { $after = $r.originalFile.Replace([string]$r.oldString, [string]$r.newString) }
                else { $after = $r.originalFile.Remove($at, $r.oldString.Length).Insert($at, [string]$r.newString) }
                Add-Version $time $r.filePath $after 'after-edit' $true
              }
            }
          } elseif ($r.oldString) {
            # Newer Claude Code versions often leave the full text out of the edit record
            $p = $r.filePath.Replace('\', '/').ToLowerInvariant()
            if (-not $lastEdit.ContainsKey($p) -or $lastEdit[$p] -lt $time) { $lastEdit[$p] = $time }
          }
          # Also the text of a Write after any change the user made to it before accepting
          if ($r.type -eq 'create' -or $r.type -eq 'update') { Add-Version $time $r.filePath $r.content 'written' $true }
        }
      }
    }
  } catch { $bad++ } finally { if ($reader) { $reader.Dispose() } elseif ($stream) { $stream.Dispose() } }
  foreach ($w in $pending.Values) { Add-Version $w.Time $w.Path $w.Text 'not-saved' $true }
}

if ($found.Count -eq 0) { Write-Output "No copies of '$Name' found in $Transcripts"; if ($bad) { Write-Output "$bad lines or files could not be read." }; exit 2 }

if (-not $Out) { $Out = Join-Path $HOME ('rescued-files\' + (Get-Date -Format 'yyyyMMdd-HHmmss')).Replace('\', [IO.Path]::DirectorySeparatorChar) }
[void](New-Item -ItemType Directory -Force -Path $Out)
$Out = (Resolve-Path -LiteralPath $Out).ProviderPath
$utf8 = New-Object Text.UTF8Encoding($false)
$n = 0; $saved = 0; $hashes = @{}; $textCopies = $false; $newestFull = @{}
foreach ($v in $found | Sort-Object Time, Seq -Descending) {
  if ($v.Source) {
    # /rewind keeps one backup per session and version; skip the ones with equal bytes
    try { $h = $v.Path.ToLowerInvariant() + '|' + (Get-FileHash -LiteralPath $v.Source -Algorithm SHA256).Hash } catch { $bad++; continue }
    if ($hashes.ContainsKey($h)) { continue }
    $hashes[$h] = $true
  }
  $n++
  $stamp = $v.Time.ToString('yyyyMMdd-HHmmss')
  $state = 'PARTIAL'; if ($v.Whole) { $state = 'full' }
  do {
    $target = Join-Path $Out ('{0:d3}_{1}_{2}_{3}_{4}' -f $n, $stamp, $v.Kind, $state, $leaf)
    $exists = Test-Path -LiteralPath $target
    if ($exists) { $n++ }
  } while ($exists)
  if ($v.Source) {
    [IO.File]::Copy($v.Source, $target, $false)
    $size = "$((Get-Item -LiteralPath $target -Force).Length) bytes"
  } else {
    [IO.File]::WriteAllText($target, $v.Text, $utf8)
    $size = "$($v.Text.Length) chars"; $textCopies = $true
  }
  $saved++
  if ($v.Whole -and $v.Kind -ne 'not-saved') {
    $p = $v.Path.Replace('\', '/').ToLowerInvariant()
    if (-not $newestFull.ContainsKey($p)) { $newestFull[$p] = $v.Time }
  }
  Write-Output ("{0}  {1} UTC  {2}  {3}  from {4}" -f [IO.Path]::GetFileName($target), $stamp, $state, $size, $v.Path)
}
Write-Output "Saved $saved version(s), newest first, to $Out"
if ($textCopies) { Write-Output "Copies marked 'backup' are byte for byte. The others are UTF-8 text, and Windows line ends (CRLF) may have become LF." }
foreach ($p in $lastEdit.Keys) {
  if (-not $newestFull.ContainsKey($p) -or $newestFull[$p] -lt $lastEdit[$p]) {
    Write-Output "Note: the log shows an edit at $($lastEdit[$p].ToString('yyyyMMdd-HHmmss')) UTC that no full copy here includes: $p"
  }
}
if ($bad) { Write-Output "$bad lines or files could not be read." }
exit 0
