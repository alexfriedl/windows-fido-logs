# windows-fido-logs

Sammelt auf einem Windows-Rechner alle Protokolle, die man braucht, um einen Versuch mit einem FIDO/NFC-Sicherheitsschlüssel (z. B. ein iPhone als Schlüssel am USB-Lesegerät) nachzuvollziehen.

## Was das Skript macht

1. Startet sich als Administrator neu (Windows fragt einmal nach).
2. Zeigt die gefundenen NFC- und Smartcard-Geräte und schaltet alle Protokolle zu WebAuthN, Smartcard, NFC und Proximity ein. Sie sind ab Werk oft aus.
3. Wartet, bis du den Versuch gemacht hast und Enter drückst.
4. Fragt, ob du zusätzlich das Chrome-Protokoll speichern willst. Meist ist das nicht nötig, Enter überspringt es. Mit `j` erklärt das Skript, wie du `chrome://device-log` in einem neuen Tab öffnest (die Adresse liegt dann schon in der Zwischenablage) und mit Strg+S als `device-log.html` speicherst.
5. Exportiert alle Einträge ab Start des Skripts, jeweils als `.evtx` und lesbar als `.txt`:

| Datei | Inhalt |
|---|---|
| `webauthn_operational` | Was Windows mit dem Schlüssel gemacht hat und welche Fehlermeldung kam |
| `smartcard-deviceenum_operational` | Wann Windows die Karte erkannt und wieder losgelassen hat |
| `kernel-pnp_*` | An- und Abmeldungen von Geräten, also ob Lesegerät oder Karte zwischendurch weg waren |
| `proximity-*`, `nfc-*` u. a. | NFC-Stack von Windows, wichtig bei eingebauten Lesern (je nach Rechner unterschiedlich viele) |
| `system-smartcard-service` | Meldungen des Smartcard-Dienstes |
| `info.txt` | Zeitraum, Notiz, Windows-, BIOS- und Browser-Version, Rechnermodell, NFC- und Smartcard-Geräte mit Treiberversion vor und nach dem Versuch, Dienste |

6. Packt alles in `fido-logs-<Datum>-<Uhrzeit>.zip` auf dem Desktop und zeigt die Datei im Explorer.

## Eingebauter NFC-Leser (z. B. Dell Precision/Latitude)

Das Skript erkennt eingebaute Leser selbst und sammelt deren Protokolle mit (alle Kanäle zu NFC, Proximity, SmartCard, WebAuthN). Damit Windows den eingebauten Leser für FIDO nutzt, muss er als Smartcard-Lesegerät auftauchen. Das Skript zeigt am Anfang alle gefundenen Geräte und warnt, wenn keins da ist. Dann prüfen:

- NFC im BIOS eingeschaltet
- Windows-Einstellungen › Netzwerk und Internet › Flugzeugmodus: NFC an
- Treiber des Herstellers installiert, bei Dell der ControlVault-Treiber (Dell SupportAssist oder dell.com/support)

Das iPhone auf das NFC-Symbol legen (meist an der Handballenauflage) und liegen lassen, bis der Versuch vorbei ist.

## Schnellstart ohne Download

PowerShell öffnen (Startmenü › „PowerShell“, Adminrechte sind nicht nötig), diese Zeile einfügen und Enter drücken:

```powershell
iwr -useb https://raw.githubusercontent.com/alexfriedl/windows-fido-logs/master/collect-fido-logs.ps1 -OutFile $env:TEMP\fido.ps1; powershell -ep bypass -File $env:TEMP\fido.ps1
```

Danach die Adminabfrage bestätigen und im neuen Fenster weitermachen wie unten ab Schritt 3. Alle Fragen lassen sich mit Enter beantworten.

## Benutzen

1. Repo auf den Windows-Rechner holen: auf GitHub angemeldet **Code › Download ZIP** und entpacken oder `gh repo clone alexfriedl/windows-fido-logs`.
2. `run.cmd` doppelklicken. Kam das Repo als ZIP per Mail oder Chat, die ZIP vor dem Entpacken mit Rechtsklick › Eigenschaften › **Zulassen** freigeben, sonst warnt Windows beim Start.
3. Hat die App auf dem iPhone ein Diagnose-Protokoll, dieses einschalten.
4. Wenn das Skript „Jetzt den Versuch machen“ zeigt: **selbst** Chrome oder Edge öffnen, webauthn.io aufrufen, Registrieren (oder Anmelden), „Sicherheitsschlüssel“ wählen und das iPhone auflegen. Danach im Skript Enter drücken und den Anweisungen folgen.
5. Die ZIP-Datei schicken, gegebenenfalls zusammen mit dem Diagnose-Export der App.

Ohne die Frage nach dem Chrome-Protokoll: `run.cmd -NoBrowser`.

## Von Hand

Dieselben Protokolle ohne Skript, in PowerShell als Administrator:

```powershell
wevtutil sl Microsoft-Windows-WebAuthN/Operational /e:true
wevtutil sl Microsoft-Windows-SmartCard-DeviceEnum/Operational /e:true
# Versuch machen, dann:
wevtutil epl Microsoft-Windows-WebAuthN/Operational "$env:USERPROFILE\Desktop\webauthn.evtx"
wevtutil epl Microsoft-Windows-SmartCard-DeviceEnum/Operational "$env:USERPROFILE\Desktop\smartcard.evtx"
wevtutil epl Microsoft-Windows-Kernel-PnP/Configuration "$env:USERPROFILE\Desktop\pnp.evtx"
```

Die eingeschalteten Protokolle bleiben an. Sie sind klein und stören nicht.
