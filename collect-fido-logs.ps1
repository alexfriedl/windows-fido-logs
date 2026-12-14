# Sammelt Windows-Protokolle für einen Versuch mit einem FIDO/NFC-Sicherheitsschlüssel und packt sie in eine ZIP-Datei.
# Funktioniert mit USB-Lesegeräten und mit eingebauten NFC-Lesern (z. B. Dell ControlVault in Latitude/Precision).
param([switch]$NoBrowser)

$ErrorActionPreference = 'Stop'

# Bei einem Fehler das Fenster offen lassen, sonst ist die Meldung sofort weg
trap {
    Write-Host ''
    Write-Host "FEHLER: $_" -ForegroundColor Red
    Write-Host $_.InvocationInfo.PositionMessage
    Read-Host 'Enter zum Schließen'
    exit 1
}

# Ereignisprotokolle einschalten und lesen geht nur als Administrator
$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"")
    if ($NoBrowser) { $argList += '-NoBrowser' }
    Start-Process powershell -Verb RunAs -ArgumentList $argList
    exit
}

$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$out = Join-Path ([Environment]::GetFolderPath('Desktop')) "fido-logs-$stamp"
New-Item -ItemType Directory -Path $out | Out-Null
$infoFile = Join-Path $out 'info.txt'

# Geräte, die mit NFC oder Smartcards zu tun haben. Eingebaute Leser heißen je nach Hersteller sehr unterschiedlich.
function Get-NfcDevices {
    Get-PnpDevice -ErrorAction SilentlyContinue | Where-Object {
        $_.Class -in @('SmartCardReader', 'SmartCard', 'Proximity', 'SmartCardFilter') -or
        $_.FriendlyName -match 'NFC|ControlVault|Contactless|Kontaktlos|Smart ?Card|Proximity|NearField|Near Field'
    } | ForEach-Object {
        $version = (Get-PnpDeviceProperty -InstanceId $_.InstanceId -KeyName 'DEVPKEY_Device_DriverVersion' -ErrorAction SilentlyContinue).Data
        [pscustomobject]@{
            Status       = $_.Status
            Class        = $_.Class
            FriendlyName = $_.FriendlyName
            Manufacturer = $_.Manufacturer
            Driver       = $version
            InstanceId   = $_.InstanceId
        }
    } | Sort-Object Class, FriendlyName
}

function Format-Devices($devices) {
    if (-not $devices) { return '  (keine)' }
    $devices | Format-Table Status, Class, FriendlyName, Manufacturer, Driver, InstanceId -AutoSize | Out-String -Width 400
}

# Alle passenden Protokolle dieses Rechners. Auf Rechnern mit eingebautem NFC gibt es oft zusätzliche Kanäle.
$pattern = 'WebAuthN|SmartCard|Smartcard|NFC|Proximity|ControlVault|Kernel-PnP/(Configuration|Device Management)'
$logs = @(Get-WinEvent -ListLog * -ErrorAction SilentlyContinue | Where-Object {
        $_.LogName -match $pattern -and $_.LogType -in @('Operational', 'Administrative')
    } | ForEach-Object { [pscustomobject]@{ Name = $_.LogName; Filter = ''; WasEnabled = $_.IsEnabled } })
# Meldungen des Smartcard-Dienstes landen im System-Protokoll
$logs += [pscustomobject]@{
    Name       = 'System'
    Filter     = "(Provider[@Name='SCardSvr'] or Provider[@Name='Microsoft-Windows-Smartcard-Server']) and "
    WasEnabled = $true
}

Write-Host ''
Write-Host '== Lesegeräte ==' -ForegroundColor Cyan
$devicesBefore = @(Get-NfcDevices)
Write-Host (Format-Devices $devicesBefore)
if (-not ($devicesBefore | Where-Object { $_.Class -eq 'SmartCardReader' -and $_.Status -eq 'OK' })) {
    Write-Host 'ACHTUNG: Kein funktionierendes Smartcard-Lesegerät gefunden.' -ForegroundColor Yellow
    Write-Host '  Windows spricht FIDO über NFC nur über ein Smartcard-Lesegerät an. Bei eingebautem NFC prüfen:'
    Write-Host '  - NFC im BIOS eingeschaltet (bei Dell meist unter "Security" oder "Connection")'
    Write-Host '  - Windows-Einstellungen > Netzwerk und Internet > Flugzeugmodus: NFC eingeschaltet'
    Write-Host '  - Treiber des Herstellers installiert (bei Dell: "ControlVault"-Treiber aus Dell SupportAssist oder dell.com/support)'
    Write-Host '  Der Versuch kann trotzdem gemacht werden, die Protokolle zeigen dann, was fehlt.'
}

Write-Host ''
Write-Host '== Protokolle ==' -ForegroundColor Cyan
$enabledNow = @()
foreach ($log in $logs) {
    if ($log.WasEnabled) { Write-Host "  an: $($log.Name)"; continue }
    try {
        $cfg = Get-WinEvent -ListLog $log.Name
        $cfg.IsEnabled = $true
        $cfg.SaveChanges()
        $enabledNow += $log.Name
        Write-Host "  eingeschaltet: $($log.Name)"
    } catch {
        Write-Host "  konnte nicht eingeschaltet werden: $($log.Name) ($($_.Exception.Message))" -ForegroundColor Yellow
    }
}

# Wenige Sekunden Puffer, damit nichts vom Anfang des Versuchs fehlt
$startUtc = (Get-Date).ToUniversalTime().AddSeconds(-5)
$startLocal = Get-Date

Write-Host ''
Write-Host 'Jetzt den Versuch machen:' -ForegroundColor Green
Write-Host '  1. Hat die App auf dem iPhone ein Diagnose-Protokoll, dieses einschalten.'
Write-Host '  2. Im Browser z. B. webauthn.io öffnen, Registrieren oder Anmelden, "Sicherheitsschlüssel" wählen.'
Write-Host '  3. iPhone auf das Lesegerät legen und liegen lassen, bis der Versuch vorbei ist.'
Write-Host '     Eingebauter Leser: Das NFC-Feld ist meist an der Handballenauflage markiert.'
Read-Host 'Wenn der Versuch vorbei ist, hier Enter drücken'
$endLocal = Get-Date
$devicesAfter = @(Get-NfcDevices)

$note = Read-Host 'Kurz notieren, was passiert ist (optional, Enter zum Überspringen)'

# Das Chrome-Protokoll ist nur eine Ergänzung: Den CTAP-Verkehr enthält schon das WebAuthN-Protokoll von Windows.
$wantBrowser = $false
if (-not $NoBrowser) {
    Write-Host ''
    $answer = Read-Host 'Zusätzlich das Chrome-Protokoll speichern? Meist nicht nötig. (j/N)'
    $wantBrowser = $answer -match '^\s*(j|ja|y|yes)\s*$'
}
if ($wantBrowser) {
    # Chrome öffnet chrome://-Seiten nicht, wenn man sie beim Start übergibt. Deshalb von Hand in die Adresszeile.
    Set-Clipboard -Value 'chrome://device-log'
    Write-Host ''
    Write-Host 'Chrome-Protokoll speichern:' -ForegroundColor Green
    Write-Host '  1. In Chrome einen neuen Tab öffnen (Strg+T).'
    Write-Host '  2. In die Adresszeile einfügen (Strg+V) und Enter. Die Adresse chrome://device-log steht schon in der Zwischenablage.'
    Write-Host '     Das ist eine Chrome-interne Seite, keine Google-Suche. In Edge stattdessen edge://device-log eintippen.'
    Write-Host '  3. Auf dieser Seite Strg+S drücken und in diesen Ordner speichern, Dateiname device-log.html:'
    Write-Host "     $out"
    Read-Host 'Nach dem Speichern Enter drücken'
}

Write-Host ''
Write-Host 'Exportiere ...' -ForegroundColor Cyan
$since = $startUtc.ToString('yyyy-MM-ddTHH:mm:ss.000Z')
foreach ($log in $logs) {
    $file = ($log.Name -replace '^Microsoft-Windows-', '' -replace '[\\/ ]', '_').ToLower()
    if ($log.Name -eq 'System') { $file = 'system-smartcard-service' }
    $query = "*[System[$($log.Filter)TimeCreated[@SystemTime>='$since']]]"
    try {
        & wevtutil epl $log.Name (Join-Path $out "$file.evtx") "/q:$query" /ow:true
        # Lesbare Fassung über Get-WinEvent, damit Umlaute in den Meldungen erhalten bleiben
        $events = @(Get-WinEvent -LogName $log.Name -FilterXPath $query -Oldest -ErrorAction SilentlyContinue)
        $events | Format-List TimeCreated, Id, LevelDisplayName, ProviderName, Message |
            Out-String -Width 400 | Out-File -FilePath (Join-Path $out "$file.txt") -Encoding utf8
        Write-Host ("  {0,-55} {1,5} Einträge" -f $log.Name, $events.Count)
    } catch {
        Write-Host "  übersprungen: $($log.Name) ($($_.Exception.Message))" -ForegroundColor Yellow
    }
}

$os = Get-CimInstance Win32_OperatingSystem
$cs = Get-CimInstance Win32_ComputerSystem
$bios = Get-CimInstance Win32_BIOS
$browserVersions = foreach ($path in @(
        "$env:ProgramFiles\Google\Chrome\Application\chrome.exe",
        "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe",
        "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe",
        "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe",
        "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe")) {
    if (Test-Path $path) { "  $path $((Get-Item $path).VersionInfo.ProductVersion)" }
}

$info = @(
    "Versuch: $($startLocal.ToString('yyyy-MM-dd HH:mm:ss')) bis $($endLocal.ToString('HH:mm:ss')) (Ortszeit, UTC-Start $since)",
    "Notiz: $note",
    "Windows: $($os.Caption) $($os.Version) Build $($os.BuildNumber)",
    "Rechner: $($cs.Manufacturer) $($cs.Model), BIOS $($bios.SMBIOSBIOSVersion)",
    '',
    'Browser:'
) + $browserVersions + @(
    '',
    'Für den Versuch eingeschaltete Protokolle:',
    $(if ($enabledNow) { $enabledNow | ForEach-Object { "  $_" } } else { '  (keine, alle waren schon an)' }),
    '',
    'NFC- und Smartcard-Geräte vor dem Versuch:',
    (Format-Devices $devicesBefore),
    'NFC- und Smartcard-Geräte nach dem Versuch:',
    (Format-Devices $devicesAfter),
    'Dienste:',
    (Get-Service SCardSvr, ScDeviceEnum, SEMgrSvc -ErrorAction SilentlyContinue |
        Format-Table Name, DisplayName, Status, StartType -AutoSize | Out-String -Width 300)
)
$info | Out-File -FilePath $infoFile -Encoding utf8

$zip = "$out.zip"
Compress-Archive -Path (Join-Path $out '*') -DestinationPath $zip -Force

Write-Host ''
Write-Host "Fertig: $zip" -ForegroundColor Green
Write-Host 'Die ZIP-Datei schicken, gegebenenfalls zusammen mit dem Diagnose-Export der App.'
Start-Process explorer.exe -ArgumentList "/select,`"$zip`""
Read-Host 'Enter zum Schließen'
