# windows-fido-logs

Sammelt auf einem Windows-Rechner alle Protokolle, die man braucht, um einen Versuch mit einem FIDO/NFC-Sicherheitsschlüssel (z. B. PasskeyGuard auf dem iPhone am USB-Lesegerät) nachzuvollziehen.

## Was das Skript macht

1. Startet sich als Administrator neu (Windows fragt einmal nach).
2. Schaltet die Protokolle `WebAuthN/Operational` und `SmartCard-DeviceEnum/Operational` ein. Sie sind ab Werk oft aus.
3. Wartet, bis du den Versuch gemacht hast und Enter drückst.
4. Öffnet `chrome://device-log` (sonst `edge://device-log`). Die Seite speicherst du mit Strg+S als `device-log.html` in den angezeigten Ordner.
5. Exportiert alle Einträge ab Start des Skripts, jeweils als `.evtx` und lesbar als `.txt`:

| Datei | Inhalt |
|---|---|
| `webauthn` | Was Windows mit dem Schlüssel gemacht hat und welche Fehlermeldung kam |
| `smartcard-deviceenum` | Wann Windows die Karte erkannt und wieder losgelassen hat |
| `pnp` | An- und Abmeldungen von Geräten, also ob Lesegerät oder Karte zwischendurch weg waren |
| `system-scardsvr` | Meldungen des Smartcard-Dienstes |
| `info.txt` | Zeitraum, deine Notiz, Windows- und Browser-Version, Lesegeräte, Dienste |

6. Packt alles in `fido-logs-<Datum>-<Uhrzeit>.zip` auf dem Desktop und zeigt die Datei im Explorer.

## Benutzen

1. Repo auf den Windows-Rechner holen: auf GitHub angemeldet **Code › Download ZIP** und entpacken oder `gh repo clone alexfriedl/windows-fido-logs`.
2. `run.cmd` doppelklicken.
3. Am iPhone Einstellungen › Diagnose einschalten.
4. Versuch machen, im Skript Enter drücken und den Anweisungen folgen.
5. Die ZIP-Datei zusammen mit dem Diagnose-Export vom iPhone schicken.

Ohne Browser-Schritt: `run.cmd -NoBrowser`.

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
