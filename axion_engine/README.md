# AXION Engine — Godot project

**UI release: 0.3.5 — Responsive layout + offline-first workspace**  
Built with Godot 4.7.2+ (Compatibility renderer), with adaptive phone/tablet layouts for portrait and landscape orientation.

AXION Engine is an XAMPP-style local PHP workspace concept. This update focuses on a polished, animated Godot interface, adaptive phone/tablet layout, and offline-first local file workflow.

## AXION Engine app icon (v0.3.1)

- Installed `icon.png` as the Godot project icon.
- Added a full-bleed 1024×1024 opaque icon with no black/white outer border.
- Added Android classic launcher icon, adaptive foreground/background, and Android 13+ monochrome icon assets.
- Added an Android ARM64 export preset wired to all icon assets (`export_presets.cfg`).
- Android adaptive icon foreground is deliberately inset to keep the AXION lettering inside the launcher safe area.

## Interface updates

- Dark navy interface with cyan/blue accents and rounded panels.
- Animated ambient background glows and a gently pulsing AXION monogram.
- Staggered fade-in transitions when changing pages.
- Button press feedback animations.
- Five navigation pages: Overview, Files, Editor, Errors, and Console.
- Responsive phone/tablet workspace with a two-column Overview layout on wide screens and a stacked layout on compact/portrait screens.
- Auto-start preference (enabled by default), saved between launches. AXION attempts to start PHP automatically after the interface loads.
- Startup state includes STARTING and a localhost connection probe on desktop; the UI only shows RUNNING after the port accepts a TCP connection.
- PHP server Start/Stop controls and a `http://localhost:8080/` URL with Copy/Open actions.
- Optional Wi-Fi/LAN access: bind to `0.0.0.0`, detect a private IPv4 address, display a shareable Wi-Fi URL, and copy it for other phones.
- LAN access can be switched off to bind only to `127.0.0.1`.
- `htdocs` file list, simple code editor, file creation, and save action.
- Console output with a Clear action.
- Code editor with line-number gutter.
- Error Inspector: check the active file or all top-level `.php` files in `htdocs`.
- Diagnostic cards show severity, error code, file, line, column when reported, PHP message, nearby source lines, suggested checks, and a Go to Line action.
- Desktop syntax checking uses `php -l` from PHP CLI. Android without the bundled PHP runtime uses a limited structural scan for unmatched brackets, unclosed strings, and block comments.
- Module status is explicit: PHP runtime is required; MySQL and phpMyAdmin are not integrated in this starter.

## What works in this source project

- Godot UI, navigation, and UI animations.
- Creates a writable `user://htdocs` directory and starter `index.php` on first launch.
- File listing, creating, loading, and saving text-based web project files.
- On desktop, Start and the optional launch auto-start run PHP's built-in development server when PHP CLI is installed and available in PATH. With Wi-Fi access enabled, the command is equivalent to:

  `php -S 0.0.0.0:8080 -t <absolute-path-to-htdocs>`

With Wi-Fi access disabled, it binds to `127.0.0.1:8080`. The same `localhost` URL works on the host device.

- Stop attempts to terminate the PHP process.
- Copy URL uses the system clipboard; Open launches the local URL in a browser.

## Open AXION from a browser on another phone (v0.3.3)

1. Start AXION Engine on the phone/computer that hosts the PHP server.
2. Keep **Allow other phones on the same Wi-Fi** enabled. AXION binds the server to `0.0.0.0:8080` and displays the host device's private IPv4 address.
3. On the host device, open `http://localhost:8080/` (or press **OPEN** in AXION). Include `:8080`; typing only `localhost` uses the browser's default port 80.
4. On another phone connected to the same Wi-Fi, type the displayed **Wi-Fi URL**, for example `http://192.168.1.5:8080/`. Use the actual address shown by AXION, not the example.
5. Press **COPY WI-FI** to copy that address. Turn the Wi-Fi access toggle off to restrict the server to the host device; changing the toggle while running restarts the server.

The other phone does not need AXION installed: it uses its browser. Both devices must be on the same reachable local network, and the router must not enable client/AP isolation. This does not make `localhost` on the second phone point to the first phone. `localhost` always refers to the device where the browser is running.

**Important Android status:** This project still does not contain the Android PHP runtime/plugin. Therefore the browser-address and LAN UI are prepared, but Start Server on an Android APK will not execute PHP until `AXIONPhpRuntime` and an Android PHP build are integrated. Desktop works when PHP CLI is installed.

## Error Inspector scope and limitations

- On desktop, when PHP CLI is available in PATH, AXION runs PHP's own syntax checker (`php -l`). Parse errors include the reported line. PHP CLI does not consistently provide a column number, so the UI says “Column not reported” when none is supplied.
- On Android, until the PHP ARM64 runtime is bundled, the fallback checker only catches selected structural issues. A clean fallback result is marked as a warning, not as a full PHP syntax pass. It is not a substitute for the PHP parser and may not understand every PHP language feature (for example, complex heredoc/nowdoc constructs).
- This version checks syntax/structure; it does not yet collect live PHP runtime warnings, exceptions, or web-server request logs from the background server process.

## Important Android limitation

This ZIP is a Godot source project, **not a finished standalone Android XAMPP APK**. On Android, the app currently creates and edits files in its app-private `user://htdocs` folder. To execute PHP inside an Android APK, the build still needs:

1. A real PHP runtime compiled for every ABI enabled in the APK (`armeabi-v7a`, `arm64-v8a`, `x86`, and `x86_64`), including its required shared libraries and extensions. A single ARM64 runtime will not cover all device architectures.
2. A native Godot Android plugin exposing the singleton `AXIONPhpRuntime` with:
   - `startServer(documentRoot: String, host: String, port: Int): Boolean`
   - `stopServer(): void`
3. An optional `lintFile(filePath)` plugin method returning `success`, `message`, `line`, `column`, and `code` so the Error Inspector can use the actual Android PHP parser.
4. Runtime testing that confirms the server has actually bound to the requested localhost port before the UI reports RUNNING.
5. A Storage Access Framework integration if users need to browse/import/export files from shared Android storage.

The Android plugin folder currently contains the integration contract only. It does not contain the PHP binary/runtime yet. The app now attempts auto-start on Android when enabled, but reports a clear runtime-missing message instead of pretending the server is running.

## Database and phpMyAdmin status

MySQL and phpMyAdmin are shown as **not integrated** in this UI update. Their ZIP source archives alone are not runnable Android services; they need compatible Android builds and dependency integration. phpMyAdmin also requires a functioning PHP runtime and database server.

## Android icon wiring

The included `Android ARM64` export preset points to the supplied AXION launcher icon files. Godot 4.7 uses the classic launcher icon plus separate adaptive foreground/background assets; the monochrome asset is optional and is supplied for themed icons. Before exporting, configure the Android SDK/export templates in Godot and review the package ID (`com.destian.axionengine`) and signing options.

## Open the project

1. Extract this ZIP.
2. Open Godot 4.7.2 or newer.
3. Select Import and choose `project.godot` from the extracted `axion_engine` folder.
4. Run the project.

## Desktop test

Install PHP CLI and make sure `php` is available in PATH. Run AXION Engine, select **Overview**, press **START SERVER**, then open `http://localhost:8080/` in your browser.

The PHP built-in server is intended for local development/testing. Do not expose it to the public internet. When Wi-Fi access is enabled, any device that can reach the host phone on that Wi-Fi network may be able to access the project. Use a trusted private network only; there is no authentication in this starter.

## Android universal export setup (v0.3.3)

The project includes an **Android Universal APK (API 24+)** export preset. It targets Android API 36 and enables `armeabi-v7a`, `arm64-v8a`, `x86`, and `x86_64` in one APK. Android network-state and Wi-Fi-state permissions are enabled for network information. See [`ANDROID_BUILD_GUIDE.md`](ANDROID_BUILD_GUIDE.md) for the requirements and export steps.

Important: Godot 4.7's Android baseline is API 24 (Android 7.0). This Godot 4 project therefore cannot honestly claim Android 5/6 support. A separate Godot 3.x legacy port is required for Android 5/6. Android 17 is Beta in the release information checked on 2026-12-15; the stable preset targets API 36 and has not been tested on Android 17 beta hardware.

The ZIP is still a source project with export configuration, not a compiled APK. Matching Godot export templates and Android SDK are needed. The PHP native runtime/plugin, MySQL, and phpMyAdmin remain unintegrated; the multi-ABI preset does not itself add those server components.


## Responsive UI + offline-first update (v0.3.5)

- App orientation now follows the device sensor (portrait and landscape).
- Navigation automatically switches between 2, 3, and 5 columns depending on available width.
- Overview cards and selected action rows stack vertically on compact screens and return to horizontal layout on wider screens.
- Outer spacing, editor height, file list height, and console height are adjusted to the current viewport.
- The workspace explicitly marks local files/editor/settings as available offline. No cloud account, external fonts, web assets, or internet connection is needed for the UI and local file editing.
- Project files remain in the app-private `user://htdocs` folder. Use Android file import/export integration in a future build to exchange files with shared storage.
- PHP execution is a separate runtime dependency: this source ZIP still does not bundle the PHP ARM runtime or `AXIONPhpRuntime` native bridge. Therefore Android offline PHP execution is not yet available; Android offline file editing is available.

## Previous auto-start + landscape update (v0.3.4)

- Previous v0.3.4 was locked to landscape; v0.3.5 now follows the device sensor and adapts layout to the active viewport.
- Overview is restructured into two columns for landscape screens; the other tools remain scrollable to fit smaller displays.
- Auto-start PHP is enabled by default. The preference is stored in `user://axion_settings.cfg` and can be disabled from Overview.
- On launch, AXION waits until its UI is ready, then attempts to start the configured PHP runtime.
- Desktop startup is verified by probing `127.0.0.1:8080` before showing RUNNING. If the port does not accept a connection, AXION reports failure and terminates the attempted process.
- Android auto-start calls `AXIONPhpRuntime.startServer` only when that native plugin exists. This ZIP still does not include the Android PHP runtime/plugin, so auto-start on Android will correctly display a missing-runtime message until it is integrated.
- The app keeps manual Start/Stop controls as a fallback.


## Suggested device layout test matrix

These are test targets, not verified device results: 320×640 portrait (narrow), 360×800 portrait, 412×915 portrait, 800×360 landscape, 915×412 landscape, and 1280×800 tablet. Rotate the device while the app is open and confirm the navigation grid and Overview/action rows reflow without clipping. Also test with Android display-size/font-size accessibility settings.
