# ClipNest

[English](README.md) · [Tiếng Việt](docs/vi.md) · [简体中文](docs/zh-Hans.md) · [日本語](docs/ja.md)

A native macOS menu bar app for gathering files across windows and finding things you copied. Shake a dragged item to bring up a small shelf, collect more items, then drag the stack to its destination.

**[Download ClipNest 1.9.2 for Mac](https://github.com/vudx6597/ClipNest/releases/latest)** · macOS 13 or later · Apple silicon and Intel · Liquid Glass on macOS 26

![Compact shelf](Shelf.png) ![Expanded selection](Grid.png)

## Get started

1. Open the DMG and drag ClipNest.app onto Applications, or extract the ZIP and move the app there. The build is self-signed and not notarized. macOS may block it. You can also build locally using the instructions below.
2. Launch the app and look for the tray icon in the menu bar. Settings includes launch at login, shelf behavior, quick sharing, shortcuts, clipboard controls and language.
3. Drag a file and shake gently back and forth for about a third of a second. A straight drag should leave the shelf hidden. You can also drop items on the menu bar icon.
4. Click the count to select files, preview, sort or reveal them in Finder. Drag the stack to copy everything, or drag a selection. Pin a shelf to keep it after dragging. The menu also supports copying to a folder and compressing to ZIP.
5. Drop onto AirDrop, Mail or Messages to open the corresponding macOS sharing UI. Choose the recipient and confirm there.

![Quick sharing](Share.png)

## Keyboard controls

| Shortcut | Action |
| --- | --- |
| ⌥ Space | Show or hide a shelf |
| ⌥ V | Toggle searchable clipboard history near the pointer |
| ⌥ ⇧ V | Create a shelf from the clipboard |
| ↑ / ↓ | Navigate matches |
| Return | Copy and paste into the previous app when Accessibility access is available |
| Esc | Close the focused window |
| ⌘ , | Open settings while ClipNest has keyboard focus |

Click any of the three shortcut buttons in Settings to record a replacement. If another app owns a shortcut, choose another combination. Without Accessibility access, Return copies the item and you can press ⌘ V yourself. Direct paste is optional and uses a synthetic Command-V in the previous app only if it is still frontmost.

The interface supports Vietnamese, English, Simplified Chinese, Japanese, Korean, Spanish, French and German. First launch uses a supported system language or falls back to English.

![Settings](Settings.png) ![Clipboard history](History.png)

## Privacy and storage

- The app requests launch at login on first run. You can disable it in Settings. Clipboard recording starts enabled and can be paused or cleared. Images can be excluded.
- History stays in memory. The default limit is 100 entries with an 8 MiB clipboard payload budget. Choose 25, 50, 100 or 200 entries and expiry on quit, after 15 minutes, one hour or one day. Closing the app always clears history. Very large images or rapid clipboard changes can be skipped.
- ClipNest skips concealed, transient and auto-generated pasteboard markers, including the older names some password managers and text expanders still use. Apps that do not mark sensitive content may still expose it to history. Pause recording before copying sensitive information.
- Pinned shelves persist in plain JSON under `~/Library/Application Support/ClipNest`, readable only by your user account. File entries reference local paths. Raw images and promised files placed on a shelf are copied to Images and Imports in that directory. Copies that no pinned shelf uses are deleted the next time ClipNest starts. Clearing history does not delete pinned shelves.
- No account or remote database is required. Sharing uses the selected macOS service.

## Build and test

Use Xcode 26 or newer with the macOS SDK. AppKit handles the interface. C handles motion detection, global shortcut registration, clipboard polling and the bounded history buffer. No Python runtime or third-party packages are needed.

```sh
git clone https://github.com/vudx6597/ClipNest.git
cd ClipNest
./build.sh
./ClipNest.app/Contents/MacOS/ClipNest --test
open ClipNest.app
```

Use `./build.sh arm64 x86_64` for a universal build. Builds are ad hoc signed by default, so macOS forgets the Accessibility permission for direct paste after every rebuild. Run `Tools/make-local-cert.sh` once to create a self-signed "ClipNest Local Signing" identity in your login keychain. `build.sh` uses it automatically, and then you grant Accessibility one more time. Set `CLIPNEST_SIGN_IDENTITY` to use another identity. The tests use sample data, open temporary windows and exercise gesture timing, clipboard filtering, keyboard navigation, drag payloads and ZIP creation. They do not send any messages or files. The universal binary was tested on Apple silicon with macOS 26. Intel and older macOS releases have not been runtime tested.

Run `./Tools/package.sh` from a clean checkout to build and test the committed source, then export a universal DMG, ZIP and SHA-256 checksums under `.build/releases/`. The script uses the local ClipNest signing identity when available.
