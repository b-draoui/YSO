# Runs on GitHub's Windows machines (thrown away after the run), with YSO's own functions: compacts a real
# .vhdx in a folder with an accent, and checks that a compaction that fails never leaves the disk attached
# (WSL could not open it any more).
$ErrorActionPreference = 'Continue'
. (Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'YSO.ps1') -Engine
$fail = @()
$dir = Join-Path $env:SystemDrive ('yso-' + [char]0xE9 + 't' + [char]0xE9)
New-Item -ItemType Directory -Path $dir -Force | Out-Null
$disk = Join-Path $dir 'test.vhdx'
foreach ($e in 'oem', 'ansi', 'utf8', 'utf8bom') {
    $enc = switch ($e) { 'oem' { [Text.Encoding]::GetEncoding([Globalization.CultureInfo]::CurrentCulture.TextInfo.OEMCodePage) } 'ansi' { [Text.Encoding]::Default } 'utf8' { New-Object Text.UTF8Encoding $false } 'utf8bom' { New-Object Text.UTF8Encoding $true } }
    $f = Join-Path $env:TEMP "$e.txt"; $v = Join-Path $dir "$e.vhdx"
    [IO.File]::WriteAllText($f, "create vdisk file=`"$v`" maximum=64 type=expandable`r`nexit", $enc)
    & diskpart.exe /s $f | Out-Null
    "::notice title=PROBE $e::code $LASTEXITCODE exists $(Test-Path -LiteralPath $v) files: $((Get-ChildItem $env:SystemDrive\ -Directory -Filter 'yso-*' | ForEach-Object Name) -join ',') cp $([Console]::OutputEncoding.CodePage)"
    Start-Sleep -Seconds 5
}
$code = Invoke-DiskPart ("create vdisk file=`"$disk`" maximum=64 type=expandable", 'exit' -join "`r`n")
if ($code -ne 0 -or -not (Test-Path -LiteralPath $disk)) { $fail += "DiskPart could not use a path with an accent (code $code)" }
else {
    $code = Invoke-VhdxCompact $disk
    if ($code -ne 0) { $fail += "compacting stopped with code $code" }
    if ((Get-DiskImage -ImagePath $disk).Attached) { $fail += 'the disk is still attached after compacting' }
    Start-Sleep -Seconds 15
    [void](Invoke-DiskPart ("select vdisk file=`"$disk`"", 'attach vdisk readonly', 'exit' -join "`r`n"))   # already attached: the next script stops there
    if (-not (Get-DiskImage -ImagePath $disk).Attached) { $fail += 'the test could not attach the disk' }
    Start-Sleep -Seconds 15
    $code = Invoke-VhdxCompact $disk
    if ($code -eq 0) { $fail += 'an attached disk was compacted: the failure was not reproduced' }
    if ((Get-DiskImage -ImagePath $disk).Attached) { $fail += 'after a failure, the disk stays attached' }
}
Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue
if (-not (Test-ProtectedPath "$env:WINDIR\System32\drivers") -or (Test-ProtectedPath "$env:WINDIR\Temp")) { $fail += 'protected folders of Windows' }
try { [void](Get-LoadStopReason -AtRest); $why = Get-LoadStopReason; if ($why) { $fail += "a load would stop at once: $why" } } catch { $fail += "temperature check: $($_.Exception.Message)" }
foreach ($f in $fail) { "::error title=Disks on real Windows::$f" }
if ($fail) { exit 1 }
'::notice title=Disks on real Windows::a .vhdx in a folder with an accent was compacted, and detached again after a failure'
