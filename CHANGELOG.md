# Changelog

All notable changes to KikAis are documented here. Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [2.12.0] - 2026-12-31

### Added
- Compact mini mode (`Ctrl+Shift+M`): HUD with eight tab lenses, live reception/send/stats/simulation controls, quick NMEA decoding, documentation search, vessel following, and full-window handoff on the same tab; mini geometry is remembered and the full window size, maximized state and position are restored on exit
- Mini top bar with app name, version, user-controlled always-on-top pin, overflow menu (update check, language, theme, settings backup, changelog, about) and explicit expand icon
- Mini mode keeps actions in the mini window: add/edit sources and destinations, all eight tools, embedded AIS editor, documentation chapters, and scrolling changelog/about/backup dialogs adapted to small windows
- Spotlight/Raycast-style command palette (`Ctrl+K`, loupe icon in both title bars): fuzzy matching with highlighted characters, keyword aliases, grouped results, contextual suggestions, recent commands, blurred backdrop, compact mini layout, and `Ctrl+Enter` to open the result in the full window
- Opt-in system tray integration (off by default): "Keep in the notification area when closing" setting in the settings dialog, mini overflow menu and palette; tray icon with active-reception indicator, dynamic show/mini/full/start-stop reception/always-on-top/quit menu and hide-to-tray actions
- Vessel selection and follow state shared between the mini map, command palette and full map

### Changed
- Theme changes now apply in a single frame without animated theme interpolation, removing repeated whole-tree rebuilds during switching
- Full title bar actions share one uniform hit area and spacing; the palette launcher is a compact loupe icon
- Linux release workflow explicitly installs `libx11-dev` and `libxi-dev` required by the tray backend

### Fixed
- Blank white window on some Impeller debug launches (`flutter run`): removed the unnecessary full-screen clip layer and request early recomposites after the window is shown and resized
- Mini feed order now matches the full Reception page
- About, changelog, settings backup and editor layouts now fit small mini windows

## [2.10.0] - 2026-12-28

### Added
- The simulator emits all 27 AIS message types, with a checkbox per type and an "All types (27)" button
- Real Class A position variants for message types 2 and 3
- Linked exchanges: binary message 6 answered by acknowledgement 7, UTC inquiry 10 answered by 11, interrogation 15 answered with the static report 5 (or 24 for Class B), and base station messages 4, 16, 17, 20, 22 and 23 on their own cadences
- Editable free-text dialogue between addressed safety messages 12 and their acknowledgements 13 ("Dialogue texts" field)
- Message type labels shared between the Simulation and Statistics tabs

## [2.9.5] - 2026-12-26

### Changed
- Upgraded to Flutter 3.50.4 and migrated Material imports to the official `material_ui` package
- CI pinned to Flutter 3.50.4, now collects line coverage and prints a summary
- Added loopback integration tests (TCP/UDP pipeline, multi-fragment decoding, file replay, 2000-frame burst, settings restore) and a reliable test runner script

### Fixed
- TCP destinations no longer drop frames during bursts (concurrent `flush()` calls on a socket are removed)
- Corrupted preferences no longer crash startup; invalid saved targets/feeds are ignored and unknown protocols fall back to outbound UDP instead of opening a listening port
- Removed feeds no longer reappear in feed status; `ForwarderService.start()` is idempotent and logging callback errors are isolated
- File and serial feeds handle frame-callback failures and oversized lines safely; simulation ticks no longer overlap and overlapping generations are serialized
- NMEA sentences with impossible fragment counts or fill-bit values are rejected

## [2.9.4] - 2026-12-20

### Added
- The map remembers its last position and zoom across restarts
- Vessel list panel on the map with search, sorting (name, distance, speed, type), map centering on selection and CSV/JSON export
- Settings backup and restore from/to a JSON file, accessible from the title bar
- About dialog showing the app version, full changelog, KikAis and third-party licenses, third-party notices and credits

## [2.9.3] - 2026-12-20

### Added
- Preview the release notes before updating: clicking the green update badge shows the changes since the installed version (fetched from the published changelog) with an "Update now" action

## [2.9.2] - 2026-12-20

### Added
- "What's new" dialog on startup after an update, listing the changes since the previously seen version; click the version number in the title bar to open the full changelog

## [2.9.1] - 2026-12-20

### Added
- Embedded offline low-resolution vector basemap (`Offline (low-res)` in the map layers menu), using Natural Earth 1:50m land polygons
- Windows release bundles AIS-catcher v0.71 with its runtime libraries, GPL notices and `THIRD_PARTY_NOTICES.md` for offline RTL-SDR reception

### Changed
- Improved spacing of the simulation form fields

### Fixed
- Offline basemap panning no longer stalls over Europe (even-odd polygon fill avoids a per-frame `Path.combine` on the Africa/Eurasia land polygon)
- Map dragging stops on pointer release (disabled `flutter_map` fling inertia)

## [2.9.0] - 2026-12-20

### Added
- Always-on-top pin in the title bar (Windows, Linux/X11 and macOS), persisted across restarts

## [2.8.0] - 2026-12-20

### Added
- Norwegian Satellite Feed (NorSat) built-in source on `153.44.253.27:5632`, with the coastal feed renamed to Norwegian Coastal Feed (Kystverket) and documented as unreachable upstream since 9 September 2026
- Per-destination AIS message type filter (`allowedTypes` on `TargetConfig`), configurable through a searchable picker in the destination dialog (select-all tri-state, per-type documentation tooltips) and persisted with the destination
- Hover tooltips on built-in feed labels explaining feed behaviour
- `CONTRIBUTING.md`, `SECURITY.md` and this `CHANGELOG.md`

### Changed
- CI now checks `dart format --set-exit-if-changed` and runs `flutter analyze --fatal-infos --fatal-warnings`
- Upgraded GitHub Actions: `actions/checkout` v7, `actions/upload-artifact` v7, `actions/download-artifact` v8, `gitleaks/gitleaks-action` v3, `softprops/action-gh-release` v3
- Upgraded `archive` from 3.6 to 4.7
- Replaced the default Flutter template description in `pubspec.yaml`

### Fixed
- AIS-catcher zip extraction now sanitizes archive paths to prevent path traversal, and is covered by tests
- Message type filtering handles NMEA 4.0 tag blocks, payloads containing commas and multi-fragment messages
- Destination editor dialog no longer disposes its text controllers during the closing animation

## [2.7.5] - 2026-12-09

### Fixed
- The Send destination page stays usable after deleting a destination

## [2.7.4] - 2026-12-02

### Changed
- Cleared the analyzer infos so `flutter analyze` is green again
- Pinned Flutter 3.41.9 in the CI and release workflows
- Documented the onboarding review requirement for every visible change

### Fixed
- RTL-SDR hardware feeds no longer restart when the window regains focus

## [2.7.3] - 2026-11-16

### Added
- Guided onboarding tour (24 steps) with real dialogs, a fake cursor and a confetti finale, replayable from the title bar

### Changed
- Refreshed the README roadmap and backlog

## [2.7.2] - 2026-11-13

### Changed
- New destinations now default to the sending role instead of listening

## [2.7.1] - 2026-11-13

### Added
- Encoder conformance audit tool

### Changed
- Conformant NMEA encoders: long messages are fragmented under the 82-character limit, variable-length types are not zero-padded, and type 23/14/26 layouts are fixed (type 26 decoding uses sentence fill bits)
- Real UDP listening target that serves every peer sending it a datagram, with clearer role-based labels
- Localized forwarding role and checksum state labels
- Dependabot, issue templates and stricter lints

### Fixed
- Checksum tool keeps every line and no longer crashes on free text
- Forwarding pipeline hardened for high throughput (bounded target queues, coalesced feed status updates)

## [2.7.0] - 2026-08-29

### Added
- Project standards, roadmap and verification tooling (`AGENTS.md`, `ROADMAP.md`, `scripts/check.ps1`)

### Changed
- Performance: hardened high-throughput pipeline and session logs

### Fixed
- Sleep/wake resilience and diagnostic instrumentation
- Fluidity fixes and diagnostic instrumentation

## [2.6.4] - 2026-08-26

### Changed
- Documentation updates

## [2.6.3] - 2026-08-25

### Added
- Channel occupancy tracking and visualization in Stats page

## [2.6.2] - 2026-08-17

### Added
- RTL-SDR improvements: null-safe UDP socket receive on stop
- RTL-SDR: replaced custom DSP with AIS-catcher external process
- Landing page with i18n showcase (10 languages)

### Fixed
- Removed broken GitHub Sponsors link from README
- Corrected release link

## [2.6.1] - 2026-08-17

### Fixed
- Patch release for 2.6.0 follow-up fixes

## [2.6.0] - 2026-08-17

### Added
- RTL-SDR Blog V4 driver support

## [2.5.0] - 2026-08-17

### Added
- RTL-SDR AIS reception improvements

## [2.4.0] - 2026-08-16

### Added
- In-app RTL-SDR AIS reception, map clear button, tooltips and documentation

## [2.3.0] - 2026-08-15

### Added
- Tools hub with full ASM catalog (148 DAC/FID messages) and editor ASM field editing

## [2.2.0] - 2026-08-13

### Added
- Internationalization in 10 languages (en, fr, es, de, pt, it, nl, zh, ja, ru) and manual update check

### Changed
- NMEA 4.0 tag block support and documentation tab

## [2.1.1] - 2026-08-11

### Fixed
- Simulation improvements

## [2.1.0] - 2026-08-11

### Added
- Simulation fleet generation improvements

## [2.0.1] - 2026-08-07

### Fixed
- Build script fixes for portable executable workflow

## [2.0.0] - 2026-08-07

### Added
- Initial stable release: AIS NMEA 0183 forwarding and visualization hub
- Flutter desktop app (Windows/Linux) with 8-tab interface
- NMEA decoding via dedicated isolate, world map with clustering/trails/vectors
- Network/file/serial feed support, UDP/TCP forwarding
- 27 AIS message types, NMEA tools, simulation engine
- Gitleaks secrets scan in CI

## [1.2.x] - 2025-08 — 2025-09

### Added
- Early releases (v1.0.0 – v1.2.1): initial development iterations

[Unreleased]: https://github.com/KikiManjaro/KikAis/compare/v2.12.0...HEAD
[2.12.0]: https://github.com/KikiManjaro/KikAis/releases/tag/v2.12.0
[2.9.4]: https://github.com/KikiManjaro/KikAis/releases/tag/v2.9.4
[2.9.3]: https://github.com/KikiManjaro/KikAis/releases/tag/v2.9.3
[2.9.2]: https://github.com/KikiManjaro/KikAis/releases/tag/v2.9.2
[2.9.1]: https://github.com/KikiManjaro/KikAis/releases/tag/v2.9.1
[2.9.0]: https://github.com/KikiManjaro/KikAis/releases/tag/v2.9.0
[2.8.0]: https://github.com/KikiManjaro/KikAis/releases/tag/v2.8.0
[2.7.5]: https://github.com/KikiManjaro/KikAis/releases/tag/v2.7.5
[2.7.4]: https://github.com/KikiManjaro/KikAis/releases/tag/v2.7.4
[2.7.3]: https://github.com/KikiManjaro/KikAis/releases/tag/v2.7.3
[2.7.2]: https://github.com/KikiManjaro/KikAis/releases/tag/v2.7.2
[2.7.1]: https://github.com/KikiManjaro/KikAis/releases/tag/v2.7.1
[2.7.0]: https://github.com/KikiManjaro/KikAis/releases/tag/2.7.0
[2.6.4]: https://github.com/KikiManjaro/KikAis/releases/tag/2.6.4
[2.6.3]: https://github.com/KikiManjaro/KikAis/releases/tag/2.6.3
[2.6.2]: https://github.com/KikiManjaro/KikAis/releases/tag/v2.6.2
[2.6.1]: https://github.com/KikiManjaro/KikAis/releases/tag/v2.6.1
[2.6.0]: https://github.com/KikiManjaro/KikAis/releases/tag/v2.6.0
[2.5.0]: https://github.com/KikiManjaro/KikAis/releases/tag/2.5.0
[2.4.0]: https://github.com/KikiManjaro/KikAis/releases/tag/2.4.0
[2.3.0]: https://github.com/KikiManjaro/KikAis/releases/tag/2.3.0
[2.2.0]: https://github.com/KikiManjaro/KikAis/releases/tag/2.2.0
[2.1.1]: https://github.com/KikiManjaro/KikAis/releases/tag/2.1.1
[2.1.0]: https://github.com/KikiManjaro/KikAis/releases/tag/2.1.0
[2.0.1]: https://github.com/KikiManjaro/KikAis/releases/tag/2.0.1
[2.0.0]: https://github.com/KikiManjaro/KikAis/releases/tag/v2.0.0
[1.2.x]: https://github.com/KikiManjaro/KikAis/releases
