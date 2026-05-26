# FastADB Release Notes

## 0.1.0-beta.9

### Resumen

FastADB v0.1.0-beta.9 se centra en incorporar y pulir el Administrador de Archivos ADB para dispositivos conectados.

### Historial de cambios

- Added a File Manager quick action for saved and detected devices.
- Added directory browsing over ADB with `/sdcard` quick access, breadcrumb navigation, refresh, and localized columns.
- Added upload, download, create folder, rename, delete, copy path, and drag-and-drop upload support.
- Added single-selection behavior by default so selecting another file clears the previous selection.
- Added explicit multi-select mode with checkboxes, select all, visible selection count, and bulk delete/download actions.
- Exposed rename and delete actions in the toolbar instead of relying on right-click context menus.
- Added confirm buttons for creating folders and renaming entries.
- Fixed Android `ls -la` parsing so `/sdcard/` lists real directory contents instead of the `/sdcard` symlink.
- Automatically refreshes the File Manager after delete, rename, create folder, and completed uploads.
- Improved the File Manager layout so it opens fullscreen without background overlap and keeps sidebar labels readable.
- Bumped the app version to `0.1.0-beta.9`.

### Artefactos

- macOS DMG
- Windows x64 ZIP
- Linux x64 TAR.GZ

## 0.1.0-beta.8

Focus: interactive ADB diagnostics and saved USB devices.

- Added an interactive Logcat viewer for saved and detected devices with live streaming, search, pause/resume, clear, follow scroll, and export support.
- Added an interactive Shell viewer for saved and detected devices with live command input, streamed output, send, and clear actions.
- Fixed the Shell and Logcat quick actions so long-running ADB sessions no longer block waiting for command completion.
- Improved USB device saving by listing connected USB devices from ADB, requiring a valid selection, and storing the selected serial with a custom alias.
- Disabled USB selection in the add-device modal when no connected USB ADB device is available.
- Standardized the initial macOS window size to `1280 x 720` to match Windows and Linux.
- Bumped the app version to `0.1.0-beta.8`.

## 0.1.0-beta.7

Focus: interactive APK installation and screenshot previews.

- Added an Install APK flow with drag-and-drop and file picker support for `.apk` files.
- Applied the Install APK flow to both saved devices and detected USB/WiFi devices.
- Added screenshot capture previews with zoomable image display.
- Added screenshot actions to save the PNG or repeat the capture without closing the dialog.
- Added macOS read-write entitlement for user-selected save destinations.
- Added tests for APK placeholder handling and binary screenshot capture.
- Bumped the app version to `0.1.0-beta.7`.

## 0.1.0-beta.6

Focus: update checks and saved device/settings polish.

- Added GitHub Releases update checking on app startup.
- Added update status and update action in the sidebar version area.
- Added a manual "Check update" control in Settings near the app information.
- Added editing for saved devices, including alias, connection details, and auto-reconnect.
- Persisted successful ADB and scrcpy verification status across Settings screen reloads.
- Invalidates saved verification status when the configured tool path changes.
- Added tests for update version comparison and persisted tool verification.
- Bumped the app version to `0.1.0-beta.6`.

## 0.1.0-beta.5

Focus: detected device workflows and public beta polish.

- Renamed the sidebar section from USB-only wording to detected devices.
- Added quick actions directly to detected USB and WiFi/TCP devices.
- Added direct scrcpy launch from detected device cards without requiring the device to be saved first.
- Fixed false `List / Android Unknown` devices caused by parsing the ADB devices header as a real device.
- Added macOS file picker entitlement for user-selected files.
- Enabled full Session Replay sampling for beta verification with text and image masking.
- Bumped the app version to `0.1.0-beta.5`.

## 0.1.0-beta.4

Focus: observability for beta builds.

- Added Sentry Flutter integration for desktop crash/error reporting.
- Enabled Sentry debug symbol and source map upload configuration.
- Added Sentry MCP project configuration for local development tools.
- Ignored local `sentry.properties` credentials.

Manual validation status:

- macOS GitHub Release artifact: pending on physical macOS release machine.
- Windows GitHub Release artifact: pending on physical/VM Windows release machine.
- Linux GitHub Release artifact: pending on physical/VM Linux release machine.

## 0.1.0-beta.3

Focus: MVP stabilization for ADB/scrcpy flows across macOS, Windows and Linux.

- Improved actionable error messages for ADB failures:
  - WiFi `adb connect` timeouts and refused connections.
  - `unauthorized` devices.
  - `offline` devices.
  - Linux USB permission and udev issues.
  - missing ADB/scrcpy binaries.
- Surfaced connect and scrcpy launch failures in the desktop UI instead of silently ignoring them.
- Added unit tests for:
  - `AdbOutputParser`
  - `AdbService`
  - `ToolsConfigService`
  - `DeviceRepository`
  - `ShortcutRepository`
- Added manual release validation checklist for downloaded GitHub Release artifacts.
- Expanded ADB/scrcpy installation documentation by platform.
- Added project-local Marionette MCP development tooling and documentation.

Manual validation status:

- macOS GitHub Release artifact: pending on physical macOS release machine.
- Windows GitHub Release artifact: pending on physical/VM Windows release machine.
- Linux GitHub Release artifact: pending on physical/VM Linux release machine.

## 0.1.0-beta.2

- Published MVP beta builds from GitHub Actions.
- Added macOS DMG packaging.
- Improved tool autodetection for desktop launches where shell `PATH` is not inherited.
- Documented beta distribution and platform notes.
