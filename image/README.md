# SD-Karten-Images

Ein Verfahren und ein Grundsystem für alle Nodes. Pro Node unterscheidet sich nur `nodes/<hostname>/`:

| Datei | Inhalt |
|---|---|
| `flows.json` | Node-RED-Flow |
| `config.txt` | Hardware, z. B. GPIO für 1-Wire |

Bisher vorhanden: `versorgung` (Raspberry Pi 1 B+).

## Karte erstellen
Voraussetzung: Linux-PC mit Docker und `make`

1. Im Hauptordner des Repositorys `.env.local` anlegen (nicht im Git):
   ```
   USER=pi
   PASSWORD=...
   ```
2. `make image NODE=versorgung` baut `image/build/versorgung.img`.
3. `make image_test NODE=versorgung` startet das Image in einem emulierten Pi 1 und prüft es, auch nach Stromausfall.
4. `lsblk` zeigt den Namen der Karte, dann `make flash NODE=versorgung DEV=/dev/sdX`. **Löscht die ganze Karte.**

## Aufbau
| Partition | Inhalt | Zugriff |
|---|---|---|
| 1 | Boot | nur lesen |
| 2 | Raspberry Pi OS Lite, Node-RED | nur lesen |
| 3 | `/data`: Flows, Logs, SSH-Schlüssel | lesen und schreiben |

- **Datenpartition defekt:** Node-RED läuft im RAM mit den Flows aus dem Image weiter.
- **Logs:** Alle 5 Minuten nach `/data/log/system.log`, höchstens 100 MB. Aktuelles zeigt `journalctl`.
- **Hänger:** Der Hardware-Watchdog startet den Pi neu.

## Ändern
- **Flows:** `nodes/<hostname>/flows.json`. Änderungen im Node-RED-Editor liegen nur auf `/data` und gehen beim Flashen verloren. Vorher ins Repository holen:
  `scp pi@versorgung:/data/node-red/flows.json image/nodes/versorgung/flows.json`
- **System:** Dateien unter `rootfs/` landen in allen Images, Dienste schaltet `build.sh`.
- **Node-RED-Module:** `package.json`, gilt für alle Nodes.
- **Updates:** Version und Prüfsumme im `Dockerfile` anpassen, neu bauen, testen, flashen.
