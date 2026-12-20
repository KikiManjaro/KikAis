# Third-party notices

KikAis bundles or runs the following unmodified third-party components. They
remain under their own licenses; nothing in the KikAis license restricts your
rights in these components.

## AIS-catcher

KikAis runs [AIS-catcher](https://github.com/jvde-github/AIS-catcher) as a
separate executable (no linking) for RTL-SDR reception. Windows release
packages bundle the unmodified **v0.71** executable and its runtime
dependencies from `AIS-catcher.x64.zip`.

- Copyright (C) 2021 - 2026 jvde.github at gmail.com. All rights reserved.
- License: GNU General Public License v3.0 (full text in `Licenses/AIS-catcher`
  next to `ais-catcher.exe`; the other bundled libraries' licenses are in the
  same `Licenses/` folder).
- Corresponding Source for this exact version:
  https://github.com/jvde-github/AIS-catcher/archive/refs/tags/v0.71.zip
  (repository: https://github.com/jvde-github/AIS-catcher/tree/v0.71).
- The binary is unmodified. If you redistribute this package, keep this notice
  and the `Licenses/` folder with `ais-catcher.exe`.

## RTL-SDR Blog drivers

The Windows package bundles the 64-bit RTL-SDR Blog V1.4.0 runtime DLLs
`rtlsdr.dll`, `pthreadVC2.dll` and `msvcr100.dll` for V3/V4/generic RTL2832U
dongles, and also provides them next to the bundled AIS-catcher executable.

- Source: https://github.com/rtlsdrblog/rtl-sdr-blog (tag `V1.4.0`,
  `Release.zip`, sha256
  `7ef33f1304647f65e5e0fde43637a73d54f076e91e651a3cecc4f55a17fd9815`).
- License: GNU General Public License v2.0. The license text is included in
  `Licenses/RTLSDR` in the Windows release package, and a copy of the
  provenance notes lives in `resources/rtlsdr/README.md` in the source
  repository.

## Flutter packages

Dart and Flutter packages listed in `pubspec.yaml` / `pubspec.lock` remain
under their respective licenses (see `pubspec.lock` and each package's
`LICENSE` file).
