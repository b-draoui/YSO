param([string]$ScriptPath, [string]$Sandbox)
# What 1.0.4 fixed after a passport on a real PC and a safety review: French Wi-Fi, a processor held back
# from the start, parts never tested, the speaker test, protected folders, Windows.old, the Recycle Bin.
$script:fail = 0
. (Join-Path $PSScriptRoot '../helpers/check.ps1')
if (Test-Path $Sandbox) { Remove-Item $Sandbox -Recurse -Force }
New-Item -ItemType Directory -Force "$Sandbox/tmp" | Out-Null
$ast = [System.Management.Automation.Language.Parser]::ParseFile($ScriptPath, [ref]$null, [ref]$null)
foreach ($fn in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)) { Invoke-Expression $fn.Extent.Text }
$src = (Get-Content -LiteralPath $ScriptPath -Raw).Replace("`r`n", "`n")
$stateText = $src.Substring($src.IndexOf('#  Settings & state')); $stateText = $stateText.Substring(0, $stateText.IndexOf('#  UI helpers'))
$env:ProgramData = "$Sandbox/ProgramData"; $env:TEMP = "$Sandbox/tmp"; $env:ProgramFiles = "$Sandbox/ProgramFiles"; $env:WINDIR = 'C:\Windows'; $env:SystemDrive = 'C:'
$DryRun = $false; $Auto = $false
Invoke-Expression $stateText
$script:FR = Get-FrenchStrings
$script:Lang = 'en'
Import-Settings

Write-Host "`n===== WI-FI ON A FRENCH WINDOWS =====" -ForegroundColor White
# The bytes netsh really sends: UTF-8, with a no-break space (C2 A0) before ":", read by PowerShell as code page 850
[System.Text.Encoding]::RegisterProvider([System.Text.CodePagesEncodingProvider]::Instance)
function ConvertTo-Console([string]$Text) { return [System.Text.Encoding]::GetEncoding(850).GetString([System.Text.Encoding]::UTF8.GetBytes($Text)) }
$nb = [string][char]0xA0
$line = ConvertTo-Console "SSID 1${nb}: Maison_5G"
Check ([int]$line[6] -eq 9516 -and [int]$line[7] -eq 225) 'the test line has the two characters seen on the real PC (9516, 225)'
Check ((ConvertFrom-NetshWifi @("Interface name${nb}: Wi-Fi", $line, "    Authentification        : WPA2 - Personnel")).Networks -eq 1) 'French: the network is counted'
Check ((ConvertFrom-NetshWifi @('SSID 1 : Home', '    BSSID 1                 : aa:bb:cc:dd:ee:ff', 'SSID 12 : Cafe')).Networks -eq 2) 'English: two networks, BSSID lines are not networks'
$w = ConvertFrom-NetshWifi @((ConvertTo-Console "    SSID${nb}: Maison_5G"), '    BSSID                  : aa:bb:cc:dd:ee:ff', (ConvertTo-Console "    Signal${nb}: 87${nb}%"))
Check ($w.Name -eq 'Maison_5G' -and $w.Signal -eq 87 -and $w.Networks -eq 0) 'the name and the signal of the network in use'
$up = @([pscustomobject]@{ Name = 'Intel AX201'; Status = 'Up' }); $down = @([pscustomobject]@{ Name = 'Intel AX201'; Status = 'Disconnected' })
Check ((Get-WifiResult 0 $up).R -eq 'ok') 'connected but no network listed: Wi-Fi works'
Check ((Get-WifiResult 0 $down).R -eq 'skip' -and (Get-WifiResult 0 $down $true).R -eq 'fail') 'not connected: not tested; broken only when Windows reports a fault'

Write-Host "`n===== THE SCORE =====" -ForegroundColor White
function New-P([double]$Start, [double]$End, [string]$Stopped = '') {
    [pscustomobject]@{
        Cpu = [pscustomobject]@{ Blender = $null; Check = [pscustomobject]@{ Seconds = 601; Workers = 16; Iterations = 1; Errors = 0; ErrorCores = @(); Sustain = [math]::Round($End / $Start, 3); PerfStart = $Start; PerfEnd = $End; LimitMin = 100; WheaDuring = 0; Stopped = $Stopped } }
        Memory = [pscustomobject]@{ LastTest = $null; Whea47 = 0; Slow = $false; Single = $false }
        Events = [pscustomobject]@{ Days = 90; Whea18 = 0; Whea19 = 0; Whea19Days = 0; GpuResetDays = 0 }
        Guided = [pscustomobject]@{ Keyboard = [pscustomobject]@{ R = 'ok'; Note = '' }; Wifi = [pscustomobject]@{ R = 'skip'; Note = '' }; Sound = [pscustomobject]@{ R = 'skip'; Note = '' } }
    }
}
function Get-Part($P, [string]$Id) { return @((Get-PassportScore $P).Components | Where-Object { $_.Id -eq $Id })[0] }
function Get-Cooling($C) { return @($C.Factors | Where-Object { $_.Name -eq 'Cooling' })[0].Score }
$slow = Get-Part (New-P 61 58.6) 'cpu'
Check ($null -eq (Get-Cooling $slow) -and "$($slow.Notes)" -match 'Held back from the start, at 61 %') 'held back at 61 % from the start: cooling not scored, and YSO says why'
Check ((Get-Cooling (Get-Part (New-P 153 134.9) 'cpu')) -eq 93) 'at full power, 88 % of its speed kept: 93, as before'
$stop = Get-Part (New-P 140 138 'too hot') 'cpu'
Check ($null -eq (Get-Cooling $stop) -and "$($stop.Notes)" -match 'stopped to protect the PC: too hot') 'a test stopped to protect the PC is not scored either'
$ram = Get-Part (New-P 120 118) 'memory'
Check ($null -eq $ram.Score -and -not $ram.Grade) 'memory never tested: no score, instead of 100'
$p = New-P 120 118; $p.Memory.Whea47 = 2
Check ((Get-Part $p 'memory').Score -eq 60) 'unless Windows logged memory errors'
$all = Get-PassportScore (New-P 120 118)
Check ($all.Global -eq 100 -and $all.Grade -eq 'A') 'a part without a score counts neither for nor against the PC'
$dev = Get-Part (New-P 120 118) 'devices'
Check ($dev.Score -eq 100 -and (Get-ScoreReason $dev) -eq 'everything tested works') 'keyboard, sound, ports: what was not tested is left out'
$p = New-P 120 118; $p.Guided.Keyboard.R = 'fail'; $p.Guided.Keyboard.Note = 'A'
Check ((Get-ScoreReason (Get-Part $p 'devices')) -eq 'Keyboard: does not work (A)') 'and what fails is named'

Write-Host "`n===== BEFORE AND DURING A LOAD =====" -ForegroundColor White
$eco = '961cc777-2547-4f9d-8174-7d86181b8a7a'
Check (@(Get-PowerBrakes $eco '' $true).Count -eq 1 -and @(Get-PowerBrakes '' '' $false).Count -eq 1 -and @(Get-PowerBrakes '00000000-0000-0000-0000-000000000000' '' $true).Count -eq 0) 'a power saving mode and the battery are said before the test'
$script:Zone = 3000; $script:Charge = 80; $script:Plugged = $true
function Get-CimInstance { param($ClassName, $Namespace, $ErrorAction)
    if ($ClassName -eq 'Win32_Battery') { return [pscustomobject]@{ EstimatedChargeRemaining = $script:Charge } }
    [pscustomobject]@{ InstanceName = 'TZ00'; CurrentTemperature = $script:Zone; CriticalTripPoint = 3780 } }
function Read-GpuSensors { return @() }
function Test-OnCharger { return $script:Plugged }
[void](Get-LoadStopReason -AtRest)
Check ((Get-LoadStopReason) -eq '') '27 C, plugged in: the test goes on'
$script:Zone = 3740
Check ((Get-LoadStopReason) -match 'switches itself off') '4 C under the temperature where Windows switches off: stop'
[void](Get-LoadStopReason -AtRest)
Check ((Get-LoadStopReason) -eq '') 'a sensor already there at rest is stuck: ignored'
$script:Zone = 3000; $script:Charge = 15; $script:Plugged = $false
Check ((Get-LoadStopReason) -match '15 % left') 'on battery with 15 % left: stop'

Write-Host "`n===== SPEAKERS =====" -ForegroundColor White
Check ((Get-SoundResult 4 4 @{}).R -eq 'ok' -and (Get-SoundResult 3 4 @{}).R -eq 'skip') 'one wrong answer out of four: not clear, instead of broken'
Check ((Get-SoundResult 0 4 @{}).Note -match 'swapped' -and (Get-SoundResult 2 4 @{ 1 = $true }).Note -match 'right speaker silent') 'all wrong: swapped; one side silent: said'

Write-Host "`n===== THE PDF =====" -ForegroundColor White
$smp = ($ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $args[0].Name -eq 'Start-GuiPassportSample' }, $true) | Select-Object -First 1).Extent.Text -replace "`r`n", "`n"
Invoke-Expression (([regex]::Match($smp, "(?s)@'\n(.*?)\n'@")).Groups[1].Value -replace 'Show-PcPassport \$p\s*$', '')
$p.When = '2026-12-25T15:08:55'; $p.Memory.LastTest = $null
$before = [System.Threading.Thread]::CurrentThread.CurrentCulture
[System.Threading.Thread]::CurrentThread.CurrentCulture = 'fr-FR'
$en = [System.Net.WebUtility]::HtmlDecode((New-PassportHtml $p (Get-PassportScore $p) -Language 'en'))
Check ($en -match 'Friday, December 25, 2026' -and $en -notmatch 'vendredi') 'an English PDF made on a French Windows has an English date'
Check ([System.Threading.Thread]::CurrentThread.CurrentCulture.Name -eq 'fr-FR') 'and the formats of the PC are back after it'
[System.Threading.Thread]::CurrentThread.CurrentCulture = $before
Check ($en -match '<td>-</td><td>-</td><td>never tested') 'a part never tested shows no score and no grade'

Write-Host "`n===== WHAT CLEANING CAN NEVER REACH =====" -ForegroundColor White
$script:Profiles = @('C:\Users\Zoe'); $env:ProgramFiles = 'C:\Program Files'
$no = @('C:\', 'C:\Windows', 'C:\Windows\System32\drivers', 'C:\Windows\WinSxS', 'C:\Windows\Installer', 'C:\Windows\TempX', 'C:\Program Files', 'C:\Users', 'C:\Users\Zoe', 'C:\Users\Zoe\Documents', 'C:\Users\Zoe\Documents\work', 'c:/users/zoe/desktop/x', 'C:\Users\Zoe\OneDrive\a') | Where-Object { -not (Test-ProtectedPath $_) }
Check (@($no).Count -eq 0) "Windows, Program Files and personal folders are refused $($no -join ', ')"
$yes = @('C:\Windows\Temp', 'C:\Windows\Logs\CBS', 'C:\Windows\MEMORY.DMP', 'C:\Windows\SoftwareDistribution\Download', 'C:\Users\Zoe\AppData\Local\Temp', 'C:\Users\Zoe\.cargo\registry\cache', 'D:\Steam\steamapps\temp') | Where-Object { Test-ProtectedPath $_ }
Check (@($yes).Count -eq 0) "the caches YSO cleans are not $($yes -join ', ')"
$proj = "$Sandbox/code/app"; New-Item -ItemType Directory -Force "$proj/bin" | Out-Null; Set-Content "$proj/app.csproj" 'x'; Set-Content "$proj/bin/keep.txt" 'x'
$script:Settings.ExcludeFolders = @("$proj/bin")
Check (@(Find-ProjectBuildFolders @("$Sandbox/code")).Count -eq 0) 'a build folder on your "never touch" list is not offered'
$script:Settings.ExcludeFolders = @()

Write-Host "`n===== WINDOWS.OLD AND THE RECYCLE BIN =====" -ForegroundColor White
$env:SystemDrive = "$Sandbox/drive"; New-Item -ItemType Directory -Force "$Sandbox/drive/Windows.old" | Out-Null
$script:Said = @(); $script:Default = $null
function Write-Info { param($Text) $script:Said += "$Text" }
function Write-Warn { param($Text) $script:Said += "$Text" }
function Confirm-Action { param([string]$Question, [bool]$Default) $script:Default = $Default; return $false }
function dism.exe { 'Error: 1168'; }
$back = Remove-WindowsOldFolder 6>$null
Check ($back -and $script:Default -eq $false -and "$($script:Said)" -match 'does not say') 'Windows gives no delay: YSO counts as if you could go back, and proposes No'
function dism.exe { 'Version: 10.0.26100.1'; 'Uninstall Window : 10' }
[void](Remove-WindowsOldFolder 6>$null)
Check ("$($script:Said)" -match [regex]::Escape((Get-Item "$Sandbox/drive/Windows.old").CreationTime.AddDays(10).ToString('d'))) 'Windows gives 10 days: the date is said'
function Get-Item { param($LiteralPath, [switch]$Force, $ErrorAction) [pscustomobject]@{ CreationTime = (Get-Date).AddDays(-90); Length = 0; FullName = $LiteralPath } }
Check (-not (Remove-WindowsOldFolder 6>$null) -and $script:Default) 'older than 60 days: only leftover files'
Remove-Item function:Get-Item
$script:Bin = [pscustomobject]@{ NukeOnDelete = 0; MaxCapacity = 500 }
function Get-Volume { param($DriveLetter, $ErrorAction) [pscustomobject]@{ UniqueId = '\\?\Volume{0a1b2c3d-0000-0000-0000-100000000000}\' } }
function Get-ItemProperty { param($LiteralPath, $ErrorAction) if (-not $script:Bin) { throw 'no key' }; $script:Bin }
Check ((Test-FitsRecycleBin 'C:\x' 400MB) -and -not (Test-FitsRecycleBin 'C:\x' 600MB)) 'a folder bigger than the Recycle Bin is not sent to it'
$script:Bin.NukeOnDelete = 1; $off = Test-FitsRecycleBin 'C:\x' 1MB; $script:Bin = $null
Check (-not $off -and (Test-FitsRecycleBin 'C:\x' 1MB) -and -not (Test-FitsRecycleBin 'C:\x' 2GB)) 'bin switched off: nothing; size unknown: only small folders'

Write-Host "`n===== SELF-TEST =====" -ForegroundColor White
$script:Got = @()
function Add-Check { param($Area, $Name, $Status, $Detail) $script:Got += "$Name=$Status" }
function Write-YsoError { }
Test-Check 'a' 'empty' { } ; Test-Check 'a' 'good' { Result-Ok } ; Test-Check 'a' 'thrown' { throw 'x' }
Check (($script:Got -join ',') -eq 'empty=BROKEN,good=OK,thrown=BROKEN') 'a check that says nothing is broken, not OK'

if ($script:fail -eq 0) { Write-Host "`nRESULT: ALL CHECKS PASSED" -ForegroundColor Green } else { Write-Host "`nRESULT: $($script:fail) FAILURE(S)" -ForegroundColor Red; exit 1 }
