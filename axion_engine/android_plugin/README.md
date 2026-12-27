# AXION Engine Android PHP runtime bridge (required for a standalone APK)

The Godot UI looks for an Android singleton named `AXIONPhpRuntime`. The native plugin contract is:

- `startServer(documentRoot: String, host: String, port: Int): Boolean`
  - `host` is `127.0.0.1` for device-only mode or `0.0.0.0` when the user explicitly enables Wi-Fi/LAN access.
  - When bound to `0.0.0.0`, other devices on the same reachable LAN can access the PHP site using the host device private IPv4 address and port. Do not open this development server to the public internet.
- `stopServer(): void`
- `lintFile(filePath: String): Dictionary` (recommended for full Android Error Inspector support)

`lintFile` should return a dictionary with these fields:

- `success: Boolean` — true only when PHP reports no syntax errors.
- `message: String` — the original PHP diagnostic message.
- `line: Int` — 1-based line number, or 0 when unavailable.
- `column: Int` — 1-based column number, or 0 when unavailable.
- `code: String` — stable diagnostic identifier, such as `PHP_PARSE_ERROR`.

The Android plugin folder is an integration contract only. It does not contain a PHP binary/runtime. A production multi-ABI Android build must package PHP for every ABI enabled in its export preset (`armeabi-v7a`, `arm64-v8a`, `x86`, and `x86_64`) and its required shared libraries/extensions. Alternatively, ship separate ABI-specific APKs. An ARM64-only runtime does not make the APK universal.

The singleton must keep the PHP process/service alive for the lifetime of the server and return a truthful start result. Do not make the Godot UI report RUNNING until the native runtime has actually bound the requested host/port. For LAN mode, confirm the listener is reachable on the requested network interfaces, not only loopback. Stop must terminate the process cleanly. Ensure the runtime serves only the selected `htdocs` directory.
