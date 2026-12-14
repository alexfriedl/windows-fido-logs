# Sammelt Windows-Protokolle für einen Versuch mit einem FIDO/NFC-Sicherheitsschlüssel und packt sie in eine ZIP-Datei
param([switch]$NoBrowser)

$ErrorActionPreference = 'Stop'

# Ereignisprotokolle einschalten und lesen geht nur als Administrator
$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"")
    if ($NoBrowser) { $argList += '-NoBrowser' }
    Start-Process powershell -Verb RunAs -ArgumentList $argList
    exit
}

$logs = @(
    @{ Name = 'Microsoft-Windows-WebAuthN/Operational'; File = 'webauthn'; Enable = $true; Filter = '' },
    @{ Name = 'Microsoft-Windows-SmartCard-DeviceEnum/Operational'; File = 'smartcard-deviceenum'; Enable = $true; Filter = '' },
    @{ Name = 'Microsoft-Windows-Kernel-PnP/Configuration'; File = 'pnp'; Enable = $false; Filter = '' },
    @{ Name = 'System'; File = 'system-scardsvr'; Enable = $false; Filter = "Provider[@Name='SCardSvr'] and " }
)

$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$out = Join-Path ([Environment]::GetFolderPath('Desktop')) "fido-logs-$stamp"
New-Item -ItemType Directory -Path $out | Out-Null

function Test-Log([string]$name) {
    # Windows PowerShell 5.1 bricht sonst bei Ausgaben auf stderr ab
    $ErrorActionPreference = 'Continue'
    & wevtutil gl $name 2>$null | Out-Null
    return $LASTEXITCODE -eq 0
}

Write-Host ''
Write-Host '== FIDO-Protokolle ==' -ForegroundColor Cyan
foreach ($log in $logs) {
    if (-not (Test-Log $log.Name)) {
        Write-Host "  fehlt auf diesem Rechner: $($log.Name)" -ForegroundColor Yellow
        continue
    }
    if ($log.Enable) {
        & wevtutil sl $log.Name /e:true
        Write-Host "  eingeschaltet: $($log.Name)"
    }
}

# Wenige Sekunden Puffer, damit nichts vom Anfang des Versuchs fehlt
$startUtc = (Get-Date).ToUniversalTime().AddSeconds(-5)
$startLocal = Get-Date

Write-Host ''
Write-Host 'Jetzt den Versuch machen (iPhone ans Lesegerät halten, im Browser anmelden).' -ForegroundColor Green
Write-Host 'Am iPhone vorher Einstellungen > Diagnose einschalten.'
Read-Host 'Wenn der Versuch vorbei ist, hier Enter drücken'
$endLocal = Get-Date

$note = Read-Host 'Kurz notieren, was passiert ist (optional, Enter zum Überspringen)'

if (-not $NoBrowser) {
    Write-Host ''
    Write-Host 'Browser-Protokoll: Die Seite device-log öffnet sich gleich.' -ForegroundColor Green
    Write-Host "Dort mit Strg+S als 'device-log.html' in diesen Ordner speichern:"
    Write-Host "  $out"
    $opened = $false
    foreach ($browser in @(@{ Exe = 'chrome'; Url = 'chrome://device-log' }, @{ Exe = 'msedge'; Url = 'edge://device-log' })) {
        try {
            Start-Process $browser.Exe -ArgumentList $browser.Url
            $opened = $true
            break
        } catch { }
    }
    if (-not $opened) { Write-Host '  Kein Chrome oder Edge gefunden, bitte chrome://device-log selbst öffnen.' -ForegroundColor Yellow }
    Read-Host 'Nach dem Speichern Enter drücken (oder einfach Enter zum Überspringen)'
}

Write-Host ''
Write-Host 'Exportiere ...' -ForegroundColor Cyan
$since = $startUtc.ToString('yyyy-MM-ddTHH:mm:ss.000Z')
foreach ($log in $logs) {
    if (-not (Test-Log $log.Name)) { continue }
    $query = "*[System[$($log.Filter)TimeCreated[@SystemTime>='$since']]]"
    & wevtutil epl $log.Name (Join-Path $out "$($log.File).evtx") "/q:$query" /ow:true
    & wevtutil qe $log.Name "/q:$query" /f:text /rd:false | Out-File -FilePath (Join-Path $out "$($log.File).txt") -Encoding utf8
    Write-Host "  $($log.File)"
}

$os = Get-CimInstance Win32_OperatingSystem
$browserVersions = foreach ($path in @(
        "$env:ProgramFiles\Google\Chrome\Application\chrome.exe",
        "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe",
        "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe")) {
    if (Test-Path $path) { "$path $((Get-Item $path).VersionInfo.ProductVersion)" }
}
$info = @(
    "Versuch: $($startLocal.ToString('yyyy-MM-dd HH:mm:ss')) bis $($endLocal.ToString('HH:mm:ss')) (Ortszeit, UTC-Start $since)",
    "Notiz: $note",
    "Windows: $($os.Caption) $($os.Version) Build $($os.BuildNumber)",
    "Rechner: $env:COMPUTERNAME",
    '',
    'Browser:'
) + $browserVersions + @('', 'Lesegeräte und Karten:')
$info | Out-File -FilePath (Join-Path $out 'info.txt') -Encoding utf8
Get-PnpDevice -Class SmartCardReader, SmartCard -ErrorAction SilentlyContinue |
    Format-Table Status, Class, FriendlyName, InstanceId -AutoSize | Out-String -Width 300 |
    Out-File -FilePath (Join-Path $out 'info.txt') -Encoding utf8 -Append
'Dienste:' | Out-File -FilePath (Join-Path $out 'info.txt') -Encoding utf8 -Append
Get-Service SCardSvr, ScDeviceEnum -ErrorAction SilentlyContinue |
    Format-Table Name, Status, StartType -AutoSize | Out-String |
    Out-File -FilePath (Join-Path $out 'info.txt') -Encoding utf8 -Append

$zip = "$out.zip"
Compress-Archive -Path (Join-Path $out '*') -DestinationPath $zip -Force

Write-Host ''
Write-Host "Fertig: $zip" -ForegroundColor Green
Write-Host 'Die ZIP-Datei zusammen mit dem Diagnose-Export vom iPhone schicken.'
Start-Process explorer.exe -ArgumentList "/select,`"$zip`""
Read-Host 'Enter zum Schließen'
