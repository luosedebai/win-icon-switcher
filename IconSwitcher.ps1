<#
  桌面快捷方式图标替换工具（随机版）
  ------------------------------------------------------------------
  与旧版的区别：
    · 旧版：固定指向 FastCopy.lnk + 施恋小狗.ico（唯一指向）
    · 新版：不指定 -ShortcutName / -IconPath 时，随机挑一个桌面快捷方式
             + 随机挑一个图标（图标池 = Icons\*.ico 及 SL 目录里的 .ico）
             + 也能从图片批量生成 .ico 进图标池（-BuildIcons）

  常用：
    IconSwitcher.cmd                     交互菜单（默认=随机替换一个）
    IconSwitcher.ps1 -Apply              随机替换一个桌面图标
    IconSwitcher.ps1 -Apply -DryRun      只预览随机结果，不真的改
    IconSwitcher.ps1 -Apply -ShortcutName 'FastCopy'   指定快捷方式（图标仍随机）
    IconSwitcher.ps1 -Apply -IconPath 'x.ico'          指定图标（快捷方式仍随机）
    IconSwitcher.ps1 -Status             查看替换历史
    IconSwitcher.ps1 -Restore            回退全部（按历史倒序）
    IconSwitcher.ps1 -BuildIcons         从 ImageDir 的图片生成 .ico 进图标池
#>
param(
  [switch]$Apply,
  [switch]$Restore,
  [switch]$Status,
  [switch]$DryRun,
  [switch]$BuildIcons,
  [switch]$IncludeUrl,
  [string]$ShortcutName = '',
  [string]$IconPath = '',
  [string]$IconDir = '',
  [string]$ImageDir = '',
  [int]$Count = 10
)

$ErrorActionPreference = 'Stop'
$root      = Split-Path -Parent $MyInvocation.MyCommand.Path
$backupDir = Join-Path $root 'IconBackup'
$iconPool  = Join-Path $root 'Icons'
$configPath = Join-Path $root 'IconSwitcher.config.json'
$desktop   = [Environment]::GetFolderPath('Desktop')
New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
New-Item -ItemType Directory -Path $iconPool  -Force | Out-Null

# ---------- 历史记录 ----------
function Get-History2 {
  if (-not (Test-Path -LiteralPath $configPath)) { return @() }
  try { $raw = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json } catch { return @() }
  if ($null -eq $raw) { return @() }
  if ($raw -is [array]) { return @($raw) }
  if ($raw.PSObject.Properties.Name -contains 'shortcut') { return @($raw) }   # 旧版单条记录，兼容
  return @()
}
function Save-History2([object[]]$items) {
  $arr = @($items)
  ConvertTo-Json -InputObject $arr -Depth 6 | Set-Content -LiteralPath $configPath -Encoding UTF8
}
function Refresh-Icons {
  Start-Process -FilePath 'ie4uinit.exe' -ArgumentList '-show' -WindowStyle Hidden -ErrorAction SilentlyContinue
  Start-Sleep -Milliseconds 250
}

# ---------- 图标池 ----------
function Get-IconPool {
  $dirs = @($iconPool)
  if ($IconDir) { $dirs += ($IconDir -split ';' | Where-Object { $_ }) }
  if ($ImageDir -and (Test-Path -LiteralPath $ImageDir)) { $dirs += $ImageDir }
  $pool = @()
  foreach ($d in ($dirs | Select-Object -Unique)) {
    if (Test-Path -LiteralPath $d) {
      $pool += @(Get-ChildItem -LiteralPath $d -Filter '*.ico' -File -ErrorAction SilentlyContinue)
    }
  }
  return @($pool | Sort-Object FullName -Unique)
}

function New-IcoFromImage {
  param([string]$ImagePath, [string]$IcoPath, [int[]]$Sizes = @(16,32,48,64,128,256))
  Add-Type -AssemblyName System.Drawing
  $src = [System.Drawing.Image]::FromFile($ImagePath)
  $payloads = New-Object System.Collections.ArrayList
  try {
    foreach ($s in $Sizes) {
      $bmp = New-Object System.Drawing.Bitmap($s, $s, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
      $g = [System.Drawing.Graphics]::FromImage($bmp)
      $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
      $g.PixelOffsetMode   = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
      $g.SmoothingMode     = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
      $g.Clear([System.Drawing.Color]::Transparent)
      $scale = [Math]::Min($s / $src.Width, $s / $src.Height)
      $w = [int][Math]::Round($src.Width * $scale)
      $h = [int][Math]::Round($src.Height * $scale)
      $g.DrawImage($src, [int](($s - $w) / 2), [int](($s - $h) / 2), $w, $h)
      $g.Dispose()

      $rect = New-Object System.Drawing.Rectangle 0, 0, $s, $s
      $locked = $bmp.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadOnly, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
      $stride = $locked.Stride
      $buf = New-Object byte[] ($stride * $s)
      [System.Runtime.InteropServices.Marshal]::Copy($locked.Scan0, $buf, 0, $buf.Length)
      $bmp.UnlockBits($locked)
      $bmp.Dispose()

      $ms = New-Object System.IO.MemoryStream
      $bw = New-Object System.IO.BinaryWriter($ms)
      $bw.Write([int]40); $bw.Write([int]$s); $bw.Write([int]($s * 2))
      $bw.Write([int16]1); $bw.Write([int16]32); $bw.Write([int]0)
      $bw.Write([int]($s * $s * 4)); $bw.Write([int]0); $bw.Write([int]0); $bw.Write([int]0); $bw.Write([int]0)
      for ($row = $s - 1; $row -ge 0; $row--) {
        $bw.Write($buf, $row * $stride, $s * 4)
      }
      $maskRow = [int][Math]::Ceiling($s / 8.0)
      $pad = (4 - ($maskRow % 4)) % 4
      $mask = New-Object byte[] (($maskRow + $pad) * $s)
      $bw.Write($mask)
      $bw.Flush()
      [void]$payloads.Add(@{ size = $s; data = $ms.ToArray() })
      $bw.Dispose(); $ms.Dispose()
    }
  } finally { $src.Dispose() }

  $fs = [System.IO.File]::Create($IcoPath)
  $w = New-Object System.IO.BinaryWriter($fs)
  try {
    $w.Write([int16]0); $w.Write([int16]1); $w.Write([int16]$payloads.Count)
    $offset = 6 + 16 * $payloads.Count
    foreach ($p in $payloads) {
      $wb = if ($p.size -ge 256) { 0 } else { $p.size }
      $w.Write([byte]$wb); $w.Write([byte]$wb); $w.Write([byte]0); $w.Write([byte]0)
      $w.Write([int16]1); $w.Write([int16]32)
      $w.Write([int]$p.data.Length); $w.Write([int]$offset)
      $offset += $p.data.Length
    }
    foreach ($p in $payloads) { $w.Write($p.data) }
  } finally { $w.Dispose(); $fs.Dispose() }
}

function Do-BuildIcons {
  Write-Host '—— 从图片生成图标池（分批）——'
  Write-Host ('  图片来源：' + $ImageDir)
  Write-Host ('  生成到  ：' + $iconPool)
  Write-Host '  规则    ：每张图生成一个同名 .ico（16/32/48/64/128/256 六种尺寸，等比缩放居中）'
  Write-Host ('  本批数量：' + $(if ($Count -le 0) { '全部剩余' } else { $Count }) + ' 个（可反复运行，每次接着往后补）')
  if (-not (Test-Path -LiteralPath $ImageDir)) {
    Write-Host ('[错误] 未指定 -ImageDir，或目录不存在：' + $ImageDir) -ForegroundColor Red
    return
  }
  $imgs = @(Get-ChildItem -LiteralPath $ImageDir -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Extension -match '^.(jpg|jpeg|png|bmp|webp)$' })
  if ($imgs.Count -eq 0) { Write-Host '[提示] 该目录里没有图片。' -ForegroundColor Yellow; return }

  $todo = @($imgs | Where-Object { -not (Test-Path -LiteralPath (Join-Path $iconPool ($_.BaseName + '.ico'))) })
  Write-Host ('  该目录图片 ' + $imgs.Count + ' 张，其中还没转过的 ' + $todo.Count + ' 张')
  if ($todo.Count -eq 0) { Write-Host '  已经全部转完了，没有新增。' -ForegroundColor Green; return }

  $pick = if ($Count -le 0) { $todo } else { @($todo | Get-Random -Count ([Math]::Min($Count, $todo.Count))) }
  $made = 0; $fail = 0
  foreach ($img in $pick) {
    $out = Join-Path $iconPool ($img.BaseName + '.ico')
    try {
      New-IcoFromImage -ImagePath $img.FullName -IcoPath $out
      $made++
      Write-Host ('  [生成] ' + $img.Name + '  ->  ' + (Split-Path $out -Leaf)) -ForegroundColor DarkGray
    } catch {
      $fail++
      Write-Host ('  [失败] ' + $img.Name + ' : ' + $_.Exception.Message) -ForegroundColor Yellow
    }
  }
  $left = $todo.Count - $made
  Write-Host ('本批完成：新生成 ' + $made + '，失败 ' + $fail) -ForegroundColor Green
  Write-Host ('图标池现在共 ' + (Get-IconPool).Count + ' 个；该目录还剩 ' + $left + ' 张没转，想继续就再跑一次。')
}
# ---------- 目标候选 ----------
function Get-ShortcutCandidates {
  $pats = @('*.lnk')
  if ($IncludeUrl) { $pats += '*.url' }
  $items = @()
  foreach ($p in $pats) { $items += @(Get-ChildItem -LiteralPath $desktop -Filter $p -File -ErrorAction SilentlyContinue) }
  return @($items)
}

function Resolve-Link([string]$name) {
  if ($name -match '\\|/') { return $name }
  $n = if ($name -match '\.(lnk|url)$') { $name } else { $name + '.lnk' }
  return (Join-Path $desktop $n)
}

function Read-LinkIcon([string]$path) {
  if ($path -like '*.url') {
    $txt = Get-Content -LiteralPath $path -Raw -ErrorAction SilentlyContinue
    if ($txt -match 'IconFile=([^\r\n]+)') { return $Matches[1].Trim() }
    return ''
  }
  return [string]((New-Object -ComObject WScript.Shell).CreateShortcut($path).IconLocation)
}

function Write-LinkIcon([string]$path, [string]$iconLocation) {
  if ($path -like '*.url') {
    $txt = Get-Content -LiteralPath $path -Raw -Encoding Default
    if ($txt -match 'IconFile=') { $txt = [Text.RegularExpressions.Regex]::Replace($txt, 'IconFile=[^\r\n]*', 'IconFile=' + $iconLocation) }
    else { $txt = $txt.TrimEnd() + "`r`nIconFile=" + $iconLocation + "`r`n" }
    Set-Content -LiteralPath $path -Value $txt -Encoding Default -NoNewline
  } else {
    $sc = (New-Object -ComObject WScript.Shell).CreateShortcut($path)
    $sc.IconLocation = $iconLocation
    $sc.Save()
  }
}

# ---------- 替换 ----------
function Do-Apply {
  # 1) 选快捷方式：指定 or 随机
  if ($ShortcutName) {
    $lnk = Resolve-Link $ShortcutName
    if (-not (Test-Path -LiteralPath $lnk)) { throw ('找不到快捷方式：' + $lnk) }
  } else {
    $cands = Get-ShortcutCandidates
    if ($cands.Count -eq 0) { throw '桌面上没有可替换的快捷方式。' }
    $lnk = ($cands | Get-Random).FullName
  }

  # 2) 选图标：指定 or 随机
  if ($IconPath) {
    if (-not (Test-Path -LiteralPath $IconPath)) { throw ('找不到图标文件：' + $IconPath) }
    $icon = (Get-Item -LiteralPath $IconPath).FullName
  } else {
    $pool = Get-IconPool
    if ($pool.Count -eq 0) { throw '图标池是空的：先运行 -BuildIcons 从图片生成 .ico，或用 -IconPath 指定。' }
    $icon = ($pool | Get-Random).FullName
  }

  $old = Read-LinkIcon $lnk
  if ($DryRun) {
    Write-Host '[预览] 不会真的修改' -ForegroundColor Yellow
    Write-Host ('  快捷方式：' + (Split-Path $lnk -Leaf))
    Write-Host ('  将替换为：' + (Split-Path $icon -Leaf))
    Write-Host ('  当前图标：' + $old)
    Write-Host ('  图标池：' + (Get-IconPool).Count + ' 个')
    return
  }

  # 3) 备份 + 记录 + 写入
  $bak = Join-Path $backupDir ((Split-Path $lnk -Leaf) + '.' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.bak')
  Copy-Item -LiteralPath $lnk -Destination $bak -Force
  Write-LinkIcon $lnk ($icon + ',0')

  $hist = @(Get-History2)
  $hist += [pscustomobject]@{
    shortcut     = $lnk
    icon         = $icon
    originalIcon = $old
    backup       = $bak
    appliedAt    = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
  }
  Save-History2 $hist
  Refresh-Icons

  Write-Host ('[已替换] ' + (Split-Path $lnk -Leaf) + '  ->  ' + (Split-Path $icon -Leaf)) -ForegroundColor Green
  Write-Host ('原始图标：' + $old)
  Write-Host ('备份路径：' + $bak)
  Write-Host ('历史条数：' + $hist.Count + '（-Restore 可整体回退）')
}

function Do-Restore {
  $hist = @(Get-History2)
  if ($hist.Count -eq 0) { Write-Host '[提示] 没有替换记录，无需回退。' -ForegroundColor Yellow; return }
  $ok = 0; $fail = 0
  for ($i = $hist.Count - 1; $i -ge 0; $i--) {
    $h = $hist[$i]
    if (-not (Test-Path -LiteralPath $h.shortcut)) { Write-Host ('[跳过] 快捷方式已不存在：' + $h.shortcut) -ForegroundColor Yellow; continue }
    try {
      if ($h.backup -and (Test-Path -LiteralPath $h.backup)) {
        Copy-Item -LiteralPath $h.backup -Destination $h.shortcut -Force
      } else {
        Write-LinkIcon $h.shortcut ([string]$h.originalIcon)
      }
      $ok++
      Write-Host ('[已回退] ' + (Split-Path $h.shortcut -Leaf) + '  (应用时间 ' + $h.appliedAt + ')') -ForegroundColor Green
    } catch {
      $fail++
      Write-Host ('[失败] ' + $h.shortcut + ' : ' + $_.Exception.Message) -ForegroundColor Red
    }
  }
  Save-History2 @()
  Refresh-Icons
  Write-Host ('回退完成：成功 ' + $ok + '，失败 ' + $fail + '（历史已清空）') -ForegroundColor Green
}

function Show-Status {
  $hist = @(Get-History2)
  Write-Host ('桌面快捷方式数：' + (Get-ShortcutCandidates).Count + '    图标池：' + (Get-IconPool).Count + ' 个')
  if ($hist.Count -eq 0) { Write-Host '替换历史：无' -ForegroundColor Yellow; return }
  Write-Host ('替换历史（共 ' + $hist.Count + ' 条，最新在后）：')
  $n = 1
  foreach ($h in $hist) {
    $cur = if (Test-Path -LiteralPath $h.shortcut) { Read-LinkIcon $h.shortcut } else { '(快捷方式不存在)' }
    Write-Host ('  ' + $n + ') ' + $h.appliedAt + '  ' + (Split-Path $h.shortcut -Leaf) + '  ->  ' + (Split-Path $h.icon -Leaf))
    Write-Host ('     当前图标：' + $cur)
    $n++
  }
}

# ---------- 入口 ----------
function Invoke-Once([string]$act) {
  switch ($act) {
    'build'   { Do-BuildIcons }
    'apply'   { Do-Apply }
    'restore' { Do-Restore }
    'status'  { Show-Status }
  }
}

# 命令行带动作 = 执行一次就退出；不带动作 = 进入菜单循环，做完继续问
$cliAction = ''
if ($BuildIcons) { $cliAction = 'build' }
elseif ($Apply) { $cliAction = 'apply' }
elseif ($Restore) { $cliAction = 'restore' }
elseif ($Status) { $cliAction = 'status' }

if ($cliAction) { Invoke-Once $cliAction; return }

while ($true) {
  Write-Host ''
  Write-Host '==========================================='
  Write-Host '   桌面图标随机替换工具'
  Write-Host ('   快捷方式候选：' + (Get-ShortcutCandidates).Count + ' 个（随机挑一个）')
  Write-Host ('   图标池：' + (Get-IconPool).Count + ' 个（随机挑一个）')
  Write-Host '==========================================='
  Write-Host '   1) 随机替换一个桌面图标'
  Write-Host '   2) 回退全部'
  Write-Host '   3) 查看当前状态'
  Write-Host '   4) 只预览随机结果（不改动）'
  Write-Host '   5) 从图片生成图标池（一次 10 个，可反复运行累积）'
  Write-Host '   0) 退出'
  Write-Host '   （直接回车 = 随机替换一个）'
  $c = Read-Host '请输入序号后回车'

  if ($c -eq '0' -or $c -match '^(q|quit|exit)$') { Write-Host '已退出。' -ForegroundColor DarkGray; break }

  try {
    switch ($c) {
      '2' { Invoke-Once 'restore' }
      '3' { Invoke-Once 'status' }
      '4' { $DryRun = $true; Invoke-Once 'apply'; $DryRun = $false }
      '5' {
        Write-Host ''
        Write-Host ('图片文件夹（默认）：' + $ImageDir)
        $p = Read-Host '图片文件夹路径，回车=用默认'
        if ($p) { $ImageDir = $p.Trim().Trim('"') }
        $n = Read-Host ('本次生成几个 .ico？回车=' + $Count)
        if ($n -and ($n -as [int])) { $Count = [int]$n }
        Invoke-Once 'build'
      }
      default { Invoke-Once 'apply' }
    }
  } catch {
    Write-Host ('[出错] ' + $_.Exception.Message) -ForegroundColor Red
  }

  Write-Host ''
  Write-Host '—— 可以继续，回车回菜单 ——' -ForegroundColor Cyan
  [void](Read-Host)
}