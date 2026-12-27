# AXION Engine Changelog

## v0.3.5 — Responsive + Offline-First Workspace
- Enabled sensor orientation to support portrait and landscape.
- Rebuilt navigation into a responsive grid that adapts to narrow and wide screens.
- Converted important action rows and the Overview columns into adaptive BoxContainers.
- Added responsive sizing for the code editor, file list, and console.
- Added an Offline Workspace status card and clarified which functions work without connectivity.
- Kept PHP runtime requirements explicit: the Android PHP binary/runtime and native bridge are still not bundled.
- Updated Android export preset version to 0.3.5 (versionCode 35).

# Changelog

## 0.3.4 — Auto-start and landscape workspace

- Changed the workspace to a landscape-first 960×540 layout with a two-column Overview.
- Added a persistent Auto-start PHP Server preference, enabled by default.
- Added automatic server startup after the UI initializes.
- Added STARTING state and a localhost TCP probe on desktop; RUNNING is shown only after the listener accepts a connection.
- Kept manual Start/Stop controls.
- Android auto-start now clearly reports the missing native PHP runtime rather than reporting a false success.

# Changelog

## 0.3.3 — Localhost and Wi-Fi browser access

- Added a direct local browser URL: `http://localhost:8080/`.
- Added automatic private IPv4 display and a Copy Wi-Fi URL action for other devices on the same network.
- Added a Wi-Fi access toggle: `0.0.0.0` for LAN mode, `127.0.0.1` for device-only mode.
- Toggling network access while the server is running restarts it to apply the new bind address.
- Added Android network-state and Wi-Fi-state permissions to the export preset.
- Clarified the localhost-versus-LAN address behavior and Android runtime limitation.


## 0.3.2 — Android multi-ABI export setup

- Added a Gradle APK export preset for Android API 24+.
- Enabled ARMv7, ARM64, x86, and x86_64 in one universal/multi-ABI APK configuration.
- Set target SDK to API 36 (Android 16 stable baseline at the time of preparation).
- Wired internet permission for future local HTTP/web tooling.
- Added Android build instructions and an explicit OS/ABI compatibility matrix.
- Documented that Godot 4.7 has a minimum Android API level of 24; Android 5/6 requires a separate legacy engine port.
- Clarified that PHP runtime, MySQL, phpMyAdmin, and a tested APK are not included yet.

## 0.3.1 — Branded app icon

- Installed AXION Engine application and Android launcher icon assets.

## 0.3.0 — Error Inspector

- Added syntax/structure error inspection interface and source navigation.

## 0.2.0 — Animated dashboard

- Added animated dashboard, navigation, file view, editor, and console UI.
