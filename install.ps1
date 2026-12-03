# Ineffable Studio installer for Windows 10 and 11. Paste this in PowerShell or in the Command Prompt:
#   powershell -ExecutionPolicy Bypass -c "irm https://raw.githubusercontent.com/picturamai22-max/ineffable-studio/main/install.ps1 | iex"
# It installs the app and what it needs to make videos: Claude Code, Git for Windows, Node.js, ffmpeg and Python.
# No administrator rights: everything goes in your own user folder. Run it again any time: it updates the app when a
# newer version is out and puts back anything missing.

& {
$ErrorActionPreference = 'Continue'
$ProgressPreference = 'SilentlyContinue'   # Windows PowerShell downloads 10x slower with its progress bar on
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072 } catch {}

$Repo = 'picturamai22-max/ineffable-studio'
$Rel = if ($env:STUDIO_RELEASES) { $env:STUDIO_RELEASES } else { "https://github.com/$Repo/releases/latest/download" }
$Name = 'Ineffable Studio'
$Local = Join-Path $HOME '.local'
$Bin = Join-Path $Local 'bin'
$Programs = Join-Path $env:LOCALAPPDATA 'Programs'
$AppDir = if ($env:STUDIO_APPS_DIR) { Join-Path $env:STUDIO_APPS_DIR $Name } else { Join-Path $Programs $Name }
$Exe = Join-Path $AppDir "$Name.exe"
$UninstallKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\IneffableStudio'
$Tmp = Join-Path ([IO.Path]::GetTempPath()) ('ineffable-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$Left = New-Object System.Collections.Generic.List[string]
$NewClaude = $false

function Step($t) { Write-Host ''; Write-Host "==> $t" -ForegroundColor White }
function Ok($t) { Write-Host "    [ok] $t" -ForegroundColor Green }
function Note($t) { Write-Host "    $t" -ForegroundColor DarkGray }
function Todo($t) { $Left.Add($t); Write-Host "    [!] $t" -ForegroundColor Yellow }
function Die($t) { throw "STOP: $t" }
function Has($n) { [bool](Get-Command $n -ErrorAction SilentlyContinue) }

function Get-File($url, $out) {
  # a big file: curl.exe (in Windows since 2018) resumes and retries; Invoke-WebRequest if it is missing
  $curl = Join-Path $env:SystemRoot 'System32\curl.exe'
  if (Test-Path -LiteralPath $curl) {
    & $curl -fL --retry 4 --retry-delay 3 --progress-bar -o $out $url
    if ($LASTEXITCODE -eq 0) { return }
    Remove-Item -LiteralPath $out -Force -ErrorAction SilentlyContinue
  }
  Invoke-WebRequest -Uri $url -OutFile $out -UseBasicParsing -ErrorAction Stop
}
function Get-Text($url) { (Invoke-WebRequest -Uri $url -UseBasicParsing -ErrorAction Stop).Content }
function Sha256($f) { (Get-FileHash -LiteralPath $f -Algorithm SHA256).Hash.ToLower() }
function Signed($f) { (Get-AuthenticodeSignature -LiteralPath $f).Status -eq 'Valid' }

function Update-Path {
  # this window sees a tool installed a moment ago
  $parts = @([Environment]::GetEnvironmentVariable('Path', 'User') -split ';') + @([Environment]::GetEnvironmentVariable('Path', 'Machine') -split ';') + @($env:Path -split ';')
  $env:Path = ($parts | Where-Object { $_ } | Select-Object -Unique) -join ';'
}
function Add-UserPath($dir) {
  # put a folder first in your own PATH (no admin), kept as written so %USERPROFILE% stays a variable
  $k = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment', $true)
  $cur = [string]$k.GetValue('Path', '', 'DoNotExpandEnvironmentNames')
  $parts = @($cur -split ';' | Where-Object { $_ })
  $there = $parts | Where-Object { [Environment]::ExpandEnvironmentVariables($_).TrimEnd('\') -ieq $dir.TrimEnd('\') }
  if (-not $there) {
    $k.SetValue('Path', ((@($dir) + $parts) -join ';'), [Microsoft.Win32.RegistryValueKind]::ExpandString)
    # tells Windows the PATH changed, so windows opened from now on see it
    [Environment]::SetEnvironmentVariable('INEFFABLE_STUDIO_TMP', '1', 'User'); [Environment]::SetEnvironmentVariable('INEFFABLE_STUDIO_TMP', $null, 'User')
  }
  $k.Close()
  if (-not (($env:Path -split ';') | Where-Object { $_.TrimEnd('\') -ieq $dir.TrimEnd('\') })) { $env:Path = "$dir;$env:Path" }
}
function Test-Python {
  foreach ($c in 'python', 'py') {
    try { $o = & $c -c 'import sys; print(sys.version_info[0])' 2>$null; if ("$o".Trim() -eq '3') { return $true } } catch {}
  }
  return $false
}
function Newer($a, $b) { try { return ([version]$a) -gt ([version]$b) } catch { return $true } }

try {
Write-Host "$Name installer (Windows)" -ForegroundColor White
New-Item -ItemType Directory -Force -Path $Tmp, $Bin | Out-Null
$os = [Environment]::OSVersion.Version
if (-not [Environment]::Is64BitOperatingSystem) { Die "$Name needs 64-bit Windows." }
if ($os.Major -lt 10 -or $os.Build -lt 17763) { Die "$Name needs Windows 10 (version 1809) or Windows 11. This PC has Windows $os." }
Note "Windows build $($os.Build), $($env:PROCESSOR_ARCHITECTURE)"

# Smart App Control (Windows 11) blocks every app that is not signed with a paid certificate. Ineffable Studio is not
# signed yet, so with it on, the app would not open: stop before installing anything.
$sac = $null
try { $sac = (Get-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\CI\Policy' -Name VerifiedAndReputablePolicyState -ErrorAction Stop).VerifiedAndReputablePolicyState } catch {}
if ($sac -eq 1) {
  Die ("Smart App Control is on in this PC's Windows Security. It blocks apps that are not signed yet, and $Name is not signed yet, " +
    "so it would not open. Nothing was installed. Tell us in the Skool group: we let you know as soon as the signed version is out.")
}
if ($sac -eq 2) { Note 'Smart App Control is in evaluation mode: it does not block apps for now.' }

# ---- Claude Code: your own, signed in with your own Claude plan ----
Step 'Claude Code'
if ((Has 'claude') -or (Test-Path -LiteralPath (Join-Path $Bin 'claude.exe'))) { Ok 'already installed' }
else {
  Note "Installing Claude Code (Anthropic's official installer) ..."
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -Command 'irm https://claude.ai/install.ps1 | iex'
  Update-Path
  if ((Has 'claude') -or (Test-Path -LiteralPath (Join-Path $Bin 'claude.exe'))) { Add-UserPath $Bin; Ok 'installed'; $NewClaude = $true }
  else { Todo 'Claude Code did not install: check that https://claude.ai opens in your browser, then run this command again.' }
}

# ---- Git for Windows: Claude Code runs its steps in Git Bash (the Studio skills are written for it) ----
Step 'Git for Windows'
$gitDir = Join-Path $Programs 'Git'
$bash = @((Join-Path $gitDir 'bin\bash.exe'), (Join-Path $env:ProgramFiles 'Git\bin\bash.exe'), (Join-Path ${env:ProgramFiles(x86)} 'Git\bin\bash.exe')) |
  Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
if ((Has 'git') -or $bash) { Ok 'already installed' }
else {
  try {
    $r = Invoke-RestMethod -Uri 'https://api.github.com/repos/git-for-windows/git/releases/latest' -UseBasicParsing -ErrorAction Stop
    $a = $r.assets | Where-Object { $_.name -match '^Git-[\d.]+-64-bit\.exe$' } | Select-Object -First 1
    if (-not $a) { throw 'no installer in the latest release' }
    Note "Installing Git for Windows $($r.tag_name -replace '^v|\.windows.*$','') (about 75 MB) ..."
    $f = Join-Path $Tmp $a.name
    Get-File $a.browser_download_url $f
    if ($a.digest -and ('sha256:' + (Sha256 $f)) -ne $a.digest) { throw 'the download was damaged' }
    if (-not (Signed $f)) { throw 'its signature does not check out' }
    $p = Start-Process -FilePath $f -ArgumentList '/VERYSILENT', '/NORESTART', '/NOCANCEL', '/SP-', '/SUPPRESSMSGBOXES', "/DIR=`"$gitDir`"", '/o:PathOption=Cmd' -Wait -PassThru
    Update-Path; Add-UserPath (Join-Path $gitDir 'cmd')
    if ($p.ExitCode -eq 0 -and (Test-Path -LiteralPath (Join-Path $gitDir 'bin\bash.exe'))) { Ok "installed in $gitDir" } else { throw "the installer ended with code $($p.ExitCode)" }
  } catch { Todo "Git for Windows did not install ($($_.Exception.Message)). Run this command again, or install it from https://git-scm.com/downloads/win" }
}

# ---- Node.js 22 or newer (the video engine runs on it), in your user folder ----
Step 'Node.js'
$nv = 0; try { $nv = [int]((& node -v 2>$null) -replace '^v(\d+).*$', '$1') } catch {}
if ($nv -ge 22) { Ok "Node.js $(& node -v) already installed" }
else {
  try {
    $base = 'https://nodejs.org/dist/latest-v22.x'
    $line = (Get-Text "$base/SHASUMS256.txt") -split "`n" | Where-Object { $_ -match '\s(node-v[\d.]+-win-x64\.zip)\s*$' } | Select-Object -First 1
    if (-not $line) { throw 'nodejs.org could not be reached' }
    $sum, $file = ($line.Trim() -split '\s+')
    Note "Installing Node.js 22 ..."
    $z = Join-Path $Tmp $file
    Get-File "$base/$file" $z
    if ((Sha256 $z) -ne $sum) { throw 'the download was damaged' }
    $x = Join-Path $Tmp 'node'; New-Item -ItemType Directory -Force -Path $x | Out-Null
    & tar.exe -xf $z -C $x
    $inner = Get-ChildItem -LiteralPath $x -Directory | Select-Object -First 1
    if (-not $inner -or -not (Test-Path -LiteralPath (Join-Path $inner.FullName 'node.exe'))) { throw 'the download does not open' }
    $nodeDir = Join-Path $Local 'node'
    Remove-Item -LiteralPath $nodeDir -Recurse -Force -ErrorAction SilentlyContinue
    Move-Item -LiteralPath $inner.FullName -Destination $nodeDir -ErrorAction Stop
    Add-UserPath $nodeDir
    Ok "Node.js $(& (Join-Path $nodeDir 'node.exe') -v) installed in $nodeDir"
  } catch { Todo "Node.js did not install ($($_.Exception.Message)). Run this command again." }
}

# ---- ffmpeg and ffprobe (cut and export the videos), in your user folder ----
Step 'ffmpeg'
if ((Has 'ffmpeg') -and (Has 'ffprobe')) { Ok 'already installed' }
elseif (-not (Has 'npm.cmd')) { Todo 'ffmpeg needs Node.js first: run this command again.' }
else {
  Note 'Installing ffmpeg ...'
  $fd = Join-Path $Local 'ffmpeg-dl'; New-Item -ItemType Directory -Force -Path $fd | Out-Null
  Push-Location -LiteralPath $fd
  try {
    if (-not (Test-Path 'package.json')) { & npm.cmd init -y *> $null }
    & npm.cmd install --silent --no-fund --no-audit ffmpeg-static '@ffprobe-installer/ffprobe' *> $null
  } finally { Pop-Location }
  try {
    $ff = Join-Path $fd 'node_modules\ffmpeg-static\ffmpeg.exe'
    $fp = (& node -e 'console.log(require(process.argv[1]).path)' (Join-Path $fd 'node_modules\@ffprobe-installer\ffprobe')) 2>$null
    Copy-Item -LiteralPath $ff -Destination (Join-Path $Bin 'ffmpeg.exe') -Force -ErrorAction Stop
    Copy-Item -LiteralPath "$fp".Trim() -Destination (Join-Path $Bin 'ffprobe.exe') -Force -ErrorAction Stop
    Add-UserPath $Bin
    & (Join-Path $Bin 'ffmpeg.exe') -version *> $null
    if ($LASTEXITCODE -eq 0) { Ok "ffmpeg installed in $Bin" } else { Todo 'ffmpeg did not start after installing. Run this command again.' }
  } catch { Todo 'ffmpeg did not install (internet connection?). Run this command again.' }
}

# ---- Python 3 (a few helper scripts) ----
Step 'Python 3'
if (Test-Python) { Ok 'already installed' }
else {
  try {
    $idx = Get-Text 'https://www.python.org/ftp/python/'
    $vers = [regex]::Matches($idx, 'href="(3\.13\.\d+)/"') | ForEach-Object { $_.Groups[1].Value } | Sort-Object { [version]$_ } -Descending
    $f = $null
    foreach ($v in $vers) {
      $try = Join-Path $Tmp "python-$v-amd64.exe"
      try { Invoke-WebRequest -Uri "https://www.python.org/ftp/python/$v/python-$v-amd64.exe" -OutFile $try -UseBasicParsing -ErrorAction Stop; $f = $try; break } catch {}
    }
    if (-not $f) { throw 'python.org could not be reached' }
    if (-not (Signed $f)) { throw 'its signature does not check out' }
    Note "Installing Python $v (for you only, no admin) ..."
    $p = Start-Process -FilePath $f -ArgumentList '/quiet', 'InstallAllUsers=0', 'PrependPath=1', 'Include_test=0', 'Include_doc=0', 'Include_launcher=0', 'Shortcuts=0' -Wait -PassThru
    Update-Path
    if ($p.ExitCode -eq 0 -and (Test-Python)) { Ok "Python $v installed" } else { throw "the installer ended with code $($p.ExitCode)" }
  } catch { Todo "Python 3 did not install ($($_.Exception.Message)). Videos can start without it; run this command again later." }
}

# ---- the app ----
Step $Name
$m = Join-Path $Tmp 'latest.json'
try { Invoke-WebRequest -Uri "$Rel/latest.json" -OutFile $m -UseBasicParsing -ErrorAction Stop } catch { Die "could not reach the download page ($Rel). Check the internet connection and run this command again." }
$j = Get-Content -LiteralPath $m -Raw | ConvertFrom-Json
$ver = [string]$j.version; $w = $j.win.x64
if (-not $ver -or -not $w -or -not $w.file -or -not $w.sha256) { Die 'the list of versions could not be read. Run this command again in a minute.' }
$cur = ''; $vf = Join-Path $AppDir 'version.txt'
if (Test-Path -LiteralPath $vf) { $cur = (Get-Content -LiteralPath $vf -Raw).Trim() }
if ($cur -and -not (Newer $ver $cur) -and (Test-Path -LiteralPath $Exe)) { Ok "$Name $cur is up to date" }
else {
  $open = { @(Get-Process -Name $Name -ErrorAction SilentlyContinue | Where-Object { $_.Path -and $_.Path -like "$AppDir\*" }).Count -gt 0 }
  if (& $open) {
    if ($env:STUDIO_FROM_APP) { for ($i = 0; $i -lt 30 -and (& $open); $i++) { Start-Sleep -Seconds 1 } }
    if (& $open) { Die "$Name is open. Close it, then run this command again." }
  }
  Note "Downloading $Name $ver ($([math]::Round($w.size / 1MB)) MB) ..."
  $z = Join-Path $Tmp $w.file
  try { Get-File "$Rel/$($w.file)" $z } catch { Die 'the download failed. Nothing was changed: run this command again.' }
  if ((Sha256 $z) -ne ([string]$w.sha256).ToLower()) { Die 'the download was damaged on the way, so it was not opened. Nothing was changed: run this command again.' }
  # unpacked next to the old app first, then swapped: a cut never leaves half an app
  $parent = Split-Path -Parent $AppDir
  $stage = Join-Path $parent ".$Name.new"
  Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue
  New-Item -ItemType Directory -Force -Path $stage | Out-Null
  & tar.exe -xf $z -C $stage
  if ($LASTEXITCODE -ne 0) { Expand-Archive -LiteralPath $z -DestinationPath $stage -Force }
  if (-not (Test-Path -LiteralPath (Join-Path $stage "$Name\$Name.exe"))) { Die 'the download does not contain the app.' }
  $old = Join-Path $parent "$Name.old"
  Remove-Item -LiteralPath $old -Recurse -Force -ErrorAction SilentlyContinue
  if (Test-Path -LiteralPath $AppDir) {
    try { Rename-Item -LiteralPath $AppDir -NewName "$Name.old" -ErrorAction Stop } catch { Die "could not move the old app aside (is $Name still open?)." }
  }
  try { Move-Item -LiteralPath (Join-Path $stage $Name) -Destination $AppDir -ErrorAction Stop }
  catch { if (Test-Path -LiteralPath $old) { Rename-Item -LiteralPath $old -NewName $Name }; Die 'could not put the new app in place; the old one is back.' }
  Remove-Item -LiteralPath $old, $stage -Recurse -Force -ErrorAction SilentlyContinue
  Get-ChildItem -LiteralPath $AppDir -Recurse -File | Unblock-File -ErrorAction SilentlyContinue

  # how to remove it: Settings > Apps lists it, and this file does the work (your videos stay)
  $un = @'
# Removes Ineffable Studio. Your videos stay in your user folder, in "Ineffable Studio".
$n = 'Ineffable Studio'; $d = Split-Path -Parent $MyInvocation.MyCommand.Path
Get-Process -Name $n -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 1
Remove-Item -LiteralPath (Join-Path ([Environment]::GetFolderPath('Programs')) "$n.lnk"), (Join-Path ([Environment]::GetFolderPath('Desktop')) "$n.lnk") -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\IneffableStudio' -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath (Join-Path $env:APPDATA $n) -Recurse -Force -ErrorAction SilentlyContinue
Set-Location -LiteralPath $env:TEMP
Remove-Item -LiteralPath $d -Recurse -Force -ErrorAction SilentlyContinue
'@
  Set-Content -LiteralPath (Join-Path $AppDir 'uninstall.ps1') -Value $un -Encoding ASCII
  New-Item -Path $UninstallKey -Force | Out-Null
  $kb = [int]((Get-ChildItem -LiteralPath $AppDir -Recurse -File | Measure-Object -Property Length -Sum).Sum / 1KB)
  $vals = [ordered]@{
    DisplayName = $Name; DisplayVersion = $ver; Publisher = 'Ineffable.ai'; DisplayIcon = "$Exe,0"; InstallLocation = $AppDir
    UninstallString = "powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$(Join-Path $AppDir 'uninstall.ps1')`""
  }
  foreach ($e in $vals.GetEnumerator()) { New-ItemProperty -Path $UninstallKey -Name $e.Key -Value $e.Value -PropertyType String -Force | Out-Null }
  foreach ($e in @{ NoModify = 1; NoRepair = 1; EstimatedSize = $kb }.GetEnumerator()) { New-ItemProperty -Path $UninstallKey -Name $e.Key -Value $e.Value -PropertyType DWord -Force | Out-Null }

  # Start menu always; the desktop shortcut only the first time (if you delete it, it stays deleted)
  $ws = New-Object -ComObject WScript.Shell
  $links = @(Join-Path ([Environment]::GetFolderPath('Programs')) "$Name.lnk")
  if (-not $cur) { $links += Join-Path ([Environment]::GetFolderPath('Desktop')) "$Name.lnk" }
  foreach ($l in $links) {
    $s = $ws.CreateShortcut($l); $s.TargetPath = $Exe; $s.WorkingDirectory = $AppDir; $s.IconLocation = "$Exe,0"
    $s.Description = 'Make videos with your own Claude Code'; $s.Save()
  }
  Ok ("$Name $ver installed in $AppDir" + $(if ($cur) { " (was $cur)" } else { '' }))
}

Step 'Done'
Note "Your videos will be in $HOME\Ineffable Studio\Videos."
if (-not $env:STUDIO_NO_OPEN -and (Test-Path -LiteralPath $Exe)) { Start-Process -FilePath $Exe -WorkingDirectory $AppDir; Ok "Opening $Name" }
if ($NewClaude) { Note 'Claude Code is new on this PC: in the app, press Sign in to Claude (one click, then Authorize in your browser).' }
if ($Left.Count -gt 0) {
  Write-Host ''; Write-Host "Installed, with $($Left.Count) thing(s) left to do:" -ForegroundColor Yellow
  foreach ($t in $Left) { Write-Host "  - $t" }
  Write-Host 'Run the same command again any time to update or repair.'
} else {
  Write-Host ''; Write-Host 'All set.' -ForegroundColor White -NoNewline; Write-Host ' Run the same command again any time to update or repair.'
}
} catch {
  $msg = "$($_.Exception.Message)" -replace '^STOP: ', ''
  $Stopped = $msg
  Write-Host ''; Write-Host 'Install stopped: ' -ForegroundColor Red -NoNewline; Write-Host $msg
} finally {
  Remove-Item -LiteralPath $Tmp -Recurse -Force -ErrorAction SilentlyContinue
  # an update started from the app: tell the app how it went, and never leave the member without it (a stopped update reopens the old one)
  if ($env:STUDIO_FROM_APP) {
    try {
      $e = Join-Path $HOME 'Ineffable Studio\.engine'; New-Item -ItemType Directory -Force -Path $e | Out-Null
      $st = [ordered]@{ ok = (-not $Stopped); version = "$ver"; why = "$Stopped"; at = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() }
      [IO.File]::WriteAllText((Join-Path $e 'update.json'), ($st | ConvertTo-Json -Compress))
    } catch {}
    if ($Stopped -and -not $env:STUDIO_NO_OPEN -and (Test-Path -LiteralPath $Exe)) { Start-Process -FilePath $Exe -WorkingDirectory $AppDir }
  }
}
}
