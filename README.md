<div align="center">

<img src="resources/FireBoat2.png" width="96" alt="KikAis">

# KikAis

**AIS data forwarding & visualization hub for NMEA 0183**

Receive, decode, visualize and rebroadcast Automatic Identification System (AIS) data — all in one desktop app.

[![Release](https://img.shields.io/github/v/release/KikiManjaro/KikAis?color=%230ea5e9&label=version)](https://github.com/KikiManjaro/KikAis/releases)
[![License: Custom](https://img.shields.io/badge/License-Custom%20(no%20redistribution)-%23f97316)](LICENSE)
[![Platform: Windows](https://img.shields.io/badge/Windows-supported-%230ea5e9?logo=windows&logoColor=white)](https://github.com/KikiManjaro/KikAis/releases)
[![Platform: Linux](https://img.shields.io/badge/Linux-supported-%23f97316?logo=linux&logoColor=white)](https://github.com/KikiManjaro/KikAis/releases)
[![CI](https://img.shields.io/github/actions/workflow/status/KikiManjaro/KikAis/ci.yml?color=%2334d399&label=CI)](https://github.com/KikiManjaro/KikAis/actions)
[![Flutter](https://img.shields.io/badge/Flutter-%2302569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Stars](https://img.shields.io/github/stars/KikiManjaro/KikAis?color=%23facc15&label=stars)](https://github.com/KikiManjaro/KikAis/stargazers)
[![Buy Me a Coffee](https://img.shields.io/badge/Buy_Me_a_Coffee-ffdd00?logo=buy-me-a-coffee&logoColor=black&style=flat)](https://www.buymeacoffee.com/kikimanjaro)

</div>

## About

KikAis is a desktop application built with **Flutter** that acts as a central hub for AIS **NMEA 0183** data. It connects to one or more data feeds, decodes the vessel information in real time, displays it on a world map, and forwards the raw stream to any number of destinations.

The application's core function is dual-layered:

1. **Forwarding** — it manages low-level network connections and rebroadcasts the aggregated AIS data over **UDP/TCP** (server & client).
2. **Processing** — it decodes NMEA 0183 sentences to extract vessel information and visualizes their live positions on an interactive world map.

This architecture keeps data handling performant while maintaining a responsive, informative user interface.

## ✨ Features

### 📡 Reception
- Built-in and user-defined **network feeds**, plus **file feeds** that replay a saved NMEA log as a live stream
- **RTL-SDR** dongle reception (V3, V4 / V4L RTL-SDR Blog and generic RTL2832U clones): powered by [AIS-catcher](https://github.com/jvde-github/AIS-catcher) — plug in a dongle, add an RTL-SDR source and receive live AIS on both VHF channels
- Built-in **Kystverket Norwegian feeds**: the coastal stream (Kystverket) and the **NorSat satellite downlink**; hover a feed name to see its description
- Live **log console** with per-frame copy, save-to-file and clear
- **Checksum validation** toggle with a live dropped-sentence counter
- Per-feed **status dots** (grey / red / orange / green) with message counts

### 🚀 Forwarding
- Send the aggregated AIS stream to **multiple destinations** simultaneously
- **UDP Server / UDP Client / TCP Client / TCP Server** transports
- Per-destination **AIS message type filter** (all types by default, or a chosen subset)
- Each destination is independently enabled and edited while the forwarder is stopped

### 🗺️ Map
- Live positions of all decoded vessels on an interactive world map
- **Marker clustering**, **vessel trails** and **speed vectors**
- Vessel **search** (name / MMSI / IMO) and **filters** (type, navigation status, country, SOG range, named only)
- Detail panel with full vessel data and a per-vessel **frame log**
- Multiple free basemaps (CARTO, OpenStreetMap, OpenTopoMap, Esri…) with an auto follow-theme option

### ✏️ Editor
- Compose and send messages of **all 27 AIS message types**
- Live NMEA preview with copy, plus inject-to-map or send-to-target actions
- **Application Specific Messages** (ASM): a catalog of **148 DAC/FID messages** with a searchable preset picker, per-type filtering and structured field editing (raw bytes or ASM fields toggle); free-text messages accept the text directly

### 🔍 Tools
- A hub of AIS/NMEA utilities with a side rail:
  - **NMEA decoder** — paste and decode one or more sentences, multi-part messages regrouped with full field-by-field breakdown
  - **Checksum** — compute / verify / fix NMEA XOR checksums
  - **MMSI lookup** — validate and identify an MMSI (MID country, station type)
  - **Speed converter** — kn · km/h · m/s · mph
  - **Binary inspector** — payload down to bits (hex, bytes, 6-bit characters)
  - **ETA calculator** — distance + speed → AIS type-5 ETA fields
  - **Radio range** — VHF-AIS radio horizon between antennas
  - **Text to binary** — free text → AIS 6-bit ASCII, hex and byte list

### 📊 Stats
- KPI cards: received / decoded rates, invalid checksums, dropped & pending fragments, parse errors
- Received-vs-decoded chart over the last minute
- **Accounting** view reconciling the received and decoded counters
- Per-feed and per-message-type breakdowns

### 🧪 Simulation
- Generate a **configurable fleet** of vessels around a chosen location
- Vessels, SAR aircraft, base stations and aids to navigation
- Position reports, static/voyage data, configurable speed, radius, interval and seed

### ⚙️ Extras
- **Isolate-based decoding** keeps the UI fluid even on high-volume streams
- Light / dark / high-contrast **themes**
- **Automatic updates** on Windows (WinSparkle), with a manual **"Check for updates"** button in the top bar; a green badge appears next to the version number when a new release is available — click it to update
- **Always-on-top pin** in the title bar (Windows, Linux/X11, macOS), persisted across restarts
- **Mini mode** (`Ctrl+Shift+M`): a compact always-on-top HUD with dedicated views for every tab, live forwarding and simulation controls, quick NMEA decoding, vessel following and a command palette (`Ctrl+K`). Expanding returns to the full window on the same tab, with its size, maximized state and pin preference restored
- **Command palette** (`Ctrl+K`, loupe icon in both title bars): Spotlight/Raycast-style floating search with fuzzy matching and highlighted letters, keyword aliases, grouped results, contextual suggestions, recent commands, and `Ctrl+Enter` to open a result in the full window
- **System tray** (opt-in, off by default): enable "Keep in the notification area when closing" in the settings dialog, mini `⋯` menu or command palette to get the tray icon with active-reception indicator and the menu for show, mini/full, start/stop reception, always on top and quit; closing then hides to the tray instead of quitting
- **Mini mode keeps you in mini**: add/edit sources and destinations, open every tool, compose messages, read documentation and open changelog/about/backup dialogs without expanding; the top bar keeps the app name and version and an overflow menu with update check, language, theme and settings
- **Offline low-res basemap**: embedded Natural Earth 1:50m world land polygons (coastlines and islands), selectable in the map layers menu, works without network
- **What's new**: before updating, clicking the green update badge previews the release notes since the installed version; after an update, a dialog lists the changes since the previously seen version; click the version number in the title bar to reopen the full changelog
- **Map memory**: the map restores its last position and zoom on the next launch
- **Vessel list & export**: searchable, sortable vessel panel on the map with CSV/JSON export of the displayed vessels
- **Settings backup**: export and restore every user setting from/to a JSON file via the title bar
- **About dialog**: version, full changelog, licenses, third-party notices and credits
- Portable executable, installer and zip distributions

## 📸 Screenshots

| Reception | Editor |
|---|---|
| ![Reception](readme_images/reception.png) | ![Editor](readme_images/editor.png) |

| Map | Map with selected ship |
|---|---|
| ![Map](readme_images/map_with_ship.png) | ![Selected ship](readme_images/map_with_selected_ship.png) |

| Tools | Stats |
|---|---|
| ![Tools](readme_images/tools.png) | ![Stats](readme_images/stats.png) |

| Simulation | Send |
|---|---|
| ![Simulation](readme_images/simulation.png) | ![Send](readme_images/send.png) |

## 🌍 Internationalization

KikAis is available in **10 languages**: English (default), Français, Español, Deutsch, Português, Italiano, Nederlands, 中文, 日本語 and Русский. The UI follows the **operating system language** by default and can be changed at any time with the **language button** in the top bar (next to the theme button). See [`docs/i18n.md`](docs/i18n.md) for the full developer documentation on how strings, plurals and the translation workflow work.

## ⬇️ Download & Install

Grab the latest release from the [Releases page](https://github.com/KikiManjaro/KikAis/releases) or the [download page](https://kikimanjaro.github.io/KikAis/):

| Platform | File | Notes |
|---|---|---|
| Windows | `kikais-setup-<version>.exe` | Per-user installer, **auto-updates** on by default |
| Windows | `kikais-windows-<version>-portable.exe` | Single-file portable executable, no install |
| Windows | `kikais-windows-<version>.zip` | Raw release bundle |
| Linux | `kikais-linux-<version>.tar.gz` | Linux release bundle |

## 🚀 Quick Start

1. Open the **Reception** tab and enable one or more feeds.
2. Press **Start** to launch the forwarder.
3. Open the **Map** tab and toggle "Show decoded vessels" (top-right) to see the live fleet.
4. Head to the **Send** tab to configure where the stream is forwarded.

## 📻 Receiving with an RTL-SDR dongle

KikAis receives AIS from an RTL-SDR dongle (V3, V4 / V4L RTL-SDR Blog and generic RTL2832U clones) via [AIS-catcher](https://github.com/jvde-github/AIS-catcher), a battle-tested open-source AIS receiver (GPLv3). AIS-catcher handles GMSK demodulation and AIS frame decoding on the two VHF channels (AIS1 161.975 MHz / AIS2 162.025 MHz).

1. **Install the Windows USB driver** (once). Plug in the dongle and install a WinUSB driver with [Zadig](https://zadig.akeo.ie/) — select **"Bulk-In, Interface (Interface 0)"** and check the USB ID shows `0BDA 2838`. On Linux, install the system `librtlsdr` package and its udev rules (`apt install librtlsdr-dev`), and blacklist the DVB-T driver (`dvb_usb_rtl28xxu`).
2. In the **Reception** tab, click **+**, choose **RTL-SDR**, pick your dongle (auto gain is recommended) and the channels, then **Add**.
3. Windows releases **bundle AIS-catcher v0.71** (with its license files and `THIRD_PARTY_NOTICES.md`) so RTL-SDR works offline out of the box. In development builds where it is absent, the app automatically downloads it from GitHub on first use, or you can point to an existing installation. The RTL-SDR Blog V4 driver DLLs are included for full compatibility.
4. Tick the source, press **Start**, and decoded vessels appear on the map / in the log. The Reception console also logs the dongle's lifecycle (opening, connected with frequency / sample rate / gain / channels, errors, stream closed, disconnected).

An antenna tuned for the marine VHF band (with a proper ground) is required for usable range; the stock mini-whip works only for very close vessels.

For developers, two helpers live under `tool/`: `sdr_probe.dart` (enumerate, stream and save raw IQ from a connected dongle) and `ais_replay.dart` (replay a saved `.cu8` capture or a real post-FM AIS audio recording through AIS-catcher to validate reception without live traffic).

## 🏗️ Architecture

AIS messages arrive continuously and need rapid updates to both the UI logs and the map markers. To keep the interface responsive:

- The **BoatManager** holds the central vessel collection (`Map<int, Boat>`) and updates the relevant boat on every incoming message.
- Message decoding is offloaded to a **dedicated isolate**, so the UI never blocks — even under heavy data load.
- The **RTL-SDR** receive chain runs via [AIS-catcher](https://github.com/jvde-github/AIS-catcher) as an external process, feeding NMEA sentences back into the app over local UDP.
- The main window is a single view built around an **IndexedStack** inside `SwipperUi`, switched through a NavigationBar with **seven tabs** (Reception, Send, Map, Editor, Decoder, Stats, Simulation).
- The map renders vessels through a custom canvas layer for smooth drawing of thousands of markers.

## Known Bugs & Roadmap

### Known bugs

- **Linux boot**: the app can occasionally fail to start (seen on Raspberry Pi); relaunching a few times works around it.
- **Map lag**: the map can become laggy under very high vessel counts or message rates.
- **Windows micro-freezes**: Skia compiles shaders at runtime, causing brief stalls on clicks and tab switches. Development builds can use Impeller (`flutter run --enable-impeller`), which removes them; release builds keep the first-use stall until Impeller becomes the Windows default.
- **Windows `Tooltip` crash workaround**: stock `Tooltip` with `ListView` can desynchronize the Windows accessibility bridge and crash the process (flutter/flutter#182444, fix tracked in flutter/flutter#190344). KikAis uses its own `HoverTooltip` (`lib/widgets.dart`).
- **Windows `auto_updater` warning**: a benign "non-platform thread" log warning from WinSparkle callbacks (leanflutter/auto_updater#68).

### Roadmap

Shipped changes are listed in [CHANGELOG.md](CHANGELOG.md).

#### Reliability & performance
- **Reception log**: restore the documented 2000-entry cap and bound the pending flush queue so a burst above 500 msg/s cannot grow memory.
- **Session archive**: batch writes instead of one open/write/close per AIS frame.
- **Reception bursts**: chunk simulator emission across frames and keep very long log lines responsive.
- **`ForwarderService` lifecycle**: add `dispose()` (and stop it from `ReceptionPage.dispose()`) so its status notifier and timers do not outlive the widget tree.
- **`BoatManager._applyReport`**: throttle counter notifications to the existing 200 ms budget instead of notifying on every change.

#### Robustness
- **`AppSettings.load()`**: guard malformed preferences JSON so a corrupted store cannot prevent startup.
- **Granular settings**: add `save*()` helpers for the stats decode toggle, checksum validation toggle and import format; keep full `save()` for low-frequency changes only.
- **Replay validation**: wire `tool/ais_replay.dart` into CI with reference AIS captures.

#### Features
- **Forwarding filters**: extend per-destination filtering beyond AIS message type (geographic zone, vessel, etc.).
- **Other platforms**: improve macOS, iOS and Android compatibility.

## 🤝 Contributing

Contributions are welcome! Feel free to open an [issue](https://github.com/KikiManjaro/KikAis/issues) for bugs or feature requests, or submit a pull request.

## ☕ Support

If you like KikAis and want to support its development, you can buy me a coffee:


[![Buy Me a Coffee](https://img.shields.io/badge/Buy_Me_a_Coffee-ffdd00?logo=buy-me-a-coffee&logoColor=black&style=for-the-badge)](https://www.buymeacoffee.com/kikimanjaro)

## 📄 License

KikAis is distributed under a **custom source-available license**: you may freely use the software, but you may **not** copy, redistribute, or resell it — in whole or in part, free or for profit. See [LICENSE](LICENSE) for the full terms. Bundled third-party components (AIS-catcher, RTL-SDR Blog DLLs) remain under their own licenses, documented in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
