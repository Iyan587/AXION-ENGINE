# AXION Engine 0.3.4 — Android Universal APK Build Guide

## What this preset is configured to build

- Output format: APK (not AAB).
- Android minimum SDK: API 24 (Android 7.0).
- Target SDK: API 36 (Android 16, current stable platform in the official Android release listing checked on 2026-12-15).
- CPU architectures: `armeabi-v7a`, `arm64-v8a`, `x86`, and `x86_64` in one multi-ABI APK.
- Package ID: `com.destian.axionengine`.
- Includes Android `INTERNET`, `ACCESS_NETWORK_STATE`, and `ACCESS_WIFI_STATE` permissions for the planned local PHP/network features.
- App version: `0.3.2` (version code `32`).
- Application icon: AXION Engine icon assets are already wired into the preset.

A multi-ABI APK is larger than a single-architecture APK. It can cover common ARM phones/tablets and x86 Android environments, provided the device meets the Android OS and graphics requirements.

## Important OS compatibility boundary

This project uses Godot 4.7. Godot 4.7's own Android export source sets `minSdk` to API 24 and the exporter default minimum to API 24. Therefore this project preset honestly uses API 24 (Android 7.0).

**Android 5.x and Android 6.x are not supported by this Godot 4.7 build.** Do not lower `gradle_build/min_sdk` to 21 as a cosmetic setting: the engine's Android build/runtime baseline is API 24. Android 5/6 support needs a separate legacy port/build using an older engine line (for example Godot 3.x), followed by independent testing. That legacy port is not included in this ZIP.

Android 16 (API 36) is the stable target baseline. Android 17 is listed as Beta 4.1 in the official Android release notes checked on 2026-12-15, with API level 37. This project targets API 36 for the stable build; it may be installed on newer Android releases if the OS accepts it, but Android 17 beta compatibility has **not** been device-tested here. Once Android 17's SDK is stable and the Godot export toolchain supports it, raise the target SDK and test again.

## Requirements before exporting

1. Install Godot 4.7 (or a compatible newer stable Godot version) and the matching Android export templates.
2. Configure the Java SDK and Android SDK paths in Godot Editor Settings.
3. Install Android SDK Platform 36 and Build Tools required by the installed Godot export template.
4. Keep the Godot Android source/build template version matched to the editor version.
5. For a release build, create and safely keep your own release keystore. Never share its passwords or private key. The preset can use Godot's debug signing for local testing; debug APKs are not production release builds.
6. Open `Project > Export`, choose `Android Universal APK (API 24+)`, and export an APK.

For Play Store distribution, create an AAB separately and use a release keystore. This preset is deliberately APK for direct installation/testing.

## What this ZIP does not contain

- No compiled APK is included; an Android SDK, matching export template, and build environment are required to produce it.
- No Android PHP ARM64 runtime or PHP native plugin is bundled yet.
- MySQL and phpMyAdmin are not integrated as Android services yet.
- The current PHP server start/stop path is not a functioning Android PHP server until the native PHP runtime/plugin is implemented. The 0.3.3 UI supports localhost and a same-Wi-Fi address, but the Android listener still requires the native PHP runtime/plugin.
- No compatibility testing across physical Android 7–17 devices has been performed in this environment.

## Suggested compatibility testing matrix

| Device OS | Expected status |
|---|---|
| Android 5.x / 6.x | Unsupported by this Godot 4.7 build |
| Android 7–15 | Within the configured API 24+ install range; device testing still required |
| Android 16 | Stable target SDK baseline (API 36); device testing still required |
| Android 17 Beta | Not verified; test against API 37 beta SDK/device |

## Multi-ABI note

The preset enables four ABIs in the same APK. All native Android plugins added later must also provide compatible native libraries for every enabled ABI, or those modules will be unavailable on some devices. The planned PHP runtime will need matching builds for each ABI; a PHP ARM64 binary alone will not make the complete app universal.


## v0.3.4 orientation and startup behavior

- The app is configured for fixed landscape orientation (`SCREEN_LANDSCAPE`, value `0`).
- The project viewport is 960×540 and uses an expanding canvas scale for different screen sizes.
- Auto-start is enabled by default and saved in app-private settings.
- Desktop: auto-start launches PHP CLI and waits for a TCP connection on `127.0.0.1:8080` before displaying RUNNING.
- Android: auto-start requires the `AXIONPhpRuntime` native plugin. This source archive does not include that plugin or PHP binaries, so a real Android server will not start until those dependencies are added.


## v0.3.5 responsive orientation and offline notes

The project now sets Android orientation to the device sensor (`SCREEN_SENSOR`), so portrait and landscape are both allowed. The UI switches tab-grid columns, stacks selected action rows, and adjusts editor/list/console heights based on the current viewport. Test at least one narrow portrait phone, one landscape phone, and a tablet/emulator if available.

The Godot UI and local `user://htdocs` file operations do not need internet access. Keep the Android INTERNET permission enabled for the local HTTP socket server planned for `localhost`; this permission does not require a live internet connection. The Android PHP runtime/plugin is still not bundled, so this project currently offers offline file editing and UI, not offline PHP execution.
