# WL Abfahrten – Garmin Connect IQ Watch App

Eine Connect IQ Watch-App (inkl. Glance-Ansicht) für **Garmin Forerunner 965**, **Forerunner 165 / 165 Music**, **vívoactive 5 (42 mm)** und **fēnix 8 (47/51 mm AMOLED & 51 mm Solar)**, die per GPS nahegelegene Wiener-Linien-Haltestellen findet und nach Auswahl die Live-Abfahrten der nächsten U-Bahnen, Straßenbahnen (Bims) und Busse über die offizielle **Wiener Linien Realtime OpenData API** anzeigt.

> **Fertige `.prg`-Dateien** zum direkten Kopieren in `GARMIN\Apps\` findest du jeweils unter **Releases**.

## Funktionen

- **GPS-Haltestellensuche ohne Extra-Server**: Alle 2.008 Wiener-Linien-Haltestellen (aus `wienerlinien-ogd-haltestellen.csv`) sind in 36 speicherschonenden Kacheln (6×6-Raster) direkt in der App eingebettet. Beim Start werden die 12 nächsten Stationen inkl. Entfernung und Verkehrsmitteln angezeigt.
- **Echtzeit-Abfahrtsmonitor**: Ruft die Wiener Linien Realtime API für die gewählte Station (bei Knoten mit Zwischen-Auswahl **U-Bahn / Bim / Bus**) ab und sortiert alle Linien **alphabetisch** (Nachtbusse immer ganz unten).
- **AMOLED-UI für Forerunner 965 (454×454)**:
  - Authentische Wiener-Linien-Farben (U1–U6, Bim, Bus, Nachtbus, S-Bahn)
  - Farbcodierter Countdown (`*` grün bei sofortiger Abfahrt, gelb bei ≤ 2 Min., weiß sonst) plus Folgeabfahrten
  - Störungs- und Stau-Indikator (`! Störung`, `Stau`)
  - Auto-Refresh alle 30 Sekunden (Fair-Use-konform) sowie manueller Refresh per `START`-Taste
  - Bedienung per Tasten (`UP`/`DOWN`/`START`/`BACK`) und Touchscreen (Wischen/Tippen)
- **Störungsdetails auf Abruf**: Bei aktiven Störungen erscheint ein Hinweis (`· !`) und im `MENU`-Menü der Punkt **„Störungen“** mit dem vollständigen Meldungstext.
- **Bis zu 5 Favoriten (GPS-Fallback) & Einstellungen**: Über die `MENU`-Taste (lang drücken) in der Abfahrtsansicht lassen sich bis zu 5 Stationen als Favoriten speichern – am GPS-Suchbildschirm reicht ein Tipp (oder `START`), um sie direkt ohne GPS-Fix zu öffnen. Unter **Einstellungen** (am Ende der Haltestellenliste) lässt sich festlegen, ob die Favoriten in der Stationsliste ganz unten (Standard) oder ganz oben erscheinen.
- **Dezente Fahrzeughinweise**: Zeigt neben den Folgeabfahrten eine kleine eisblaue Schneeflocke bei klimatisierten Fahrzeugen (`cooling`) sowie ein dezentes `NF` bei Niederflur/Barrierefreiheit (`barrierFree`).
- **Live-Uhrzeit & Offline-Fallback**: Zeigt im Header immer die aktuelle Uhrzeit und behält bei einem kurzen Verbindungsabbruch die zuletzt geladenen Abfahrten sichtbar (`Offline · HH:MM`).
- **Smarte Glance-Ansicht**: Zeigt in der Widget-Schleife bis zu 15 Minuten nach dem letzten Öffnen den weiterlaufenden Countdown der nächsten Abfahrt (ohne Extra-Akkuverbrauch), danach die zuletzt gewählte Haltestelle.

## Bauen & im Simulator testen

Voraussetzung: Installiertes [Garmin Connect IQ SDK](https://developer.garmin.com/connect-iq/sdk/), Java (JRE/JDK) sowie ein eigener Garmin Developer Key (`developer_key.der` im Projektordner, über `$env:GARMIN_DEV_KEY` oder via `-DeveloperKey <Pfad>`).

```powershell
# Bauen (Debug)
powershell -ExecutionPolicy Bypass -File scripts\build.ps1

# Bauen und direkt im Connect IQ Simulator starten
powershell -ExecutionPolicy Bypass -File scripts\build.ps1 -Run

# Release-Build für Forerunner 965
powershell -ExecutionPolicy Bypass -File scripts\build.ps1 -Release -Device fr965

# Release-Build für Forerunner 165 / 165 Music
powershell -ExecutionPolicy Bypass -File scripts\build.ps1 -Release -Device fr165
powershell -ExecutionPolicy Bypass -File scripts\build.ps1 -Release -Device fr165m

# Release-Build für vívoactive 5 (42 mm)
powershell -ExecutionPolicy Bypass -File scripts\build.ps1 -Release -Device vivoactive5

# Release-Build für fēnix 8 (47/51 mm AMOLED & 51 mm Solar)
powershell -ExecutionPolicy Bypass -File scripts\build.ps1 -Release -Device fenix847mm
powershell -ExecutionPolicy Bypass -File scripts\build.ps1 -Release -Device fenix8solar51mm
```

> **Tipp für den Simulator**: Unter **Simulation → Activity Data → Set Position** z. B. `48.2085, 16.3731` (Stephansplatz) oder `48.1986, 16.3700` (Karlsplatz) eintragen — oder im Startbildschirm direkt `START` drücken, um mit Wien Zentrum zu testen.

## Auf der Forerunner 965 installieren (Sideload)

1. Release-Build erstellen: `powershell -ExecutionPolicy Bypass -File scripts\build.ps1 -Release`
2. Forerunner 965 per USB mit dem PC verbinden.
3. `bin\Abfahrtsmonitor.prg` in den Ordner `GARMIN\Apps\` auf der Uhr kopieren.
4. Uhr sicher trennen – die App erscheint unter **WL Abfahrten** (benötigt gekoppeltes Smartphone mit Garmin Connect für die Internetverbindung zur Wiener-Linien-API).

## Haltestellenliste aktualisieren

Falls die Wiener Linien neue Haltestellen hinzufügen:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\update_stops.ps1 -Download
powershell -ExecutionPolicy Bypass -File scripts\build.ps1
```
