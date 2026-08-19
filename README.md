![Copu banner: three fingertip gestures summon saved text snippets above a trackpad](Support/READMEBanner.png)

# Copu

Tap the trackpad with **three fingers** — anywhere, in any app — and a small panel
pops up at your cursor with your saved text snippets and prompts. Type to filter,
hit **Enter**, and the snippet is pasted straight into the app you were in. The
panel never steals focus from the app you're working in.

Native Swift + SwiftUI, zero dependencies, ~3 MB.

## Requirements

- macOS 14 Sonoma or later
- Xcode 15 or later, including the Swift command-line tools
- A built-in Mac trackpad or Magic Trackpad for the gesture (the menu-bar action
  remains available without one)

## Build & run

```sh
./build.sh --run
```

That produces `build/Copu.app` and launches it. Copu lives in the menu bar
(clipboard icon) — no Dock icon.

Fresh builds are ad-hoc signed and require no certificate setup. If you already
have a local code-signing identity and want macOS privacy grants to survive
rebuilds, opt in explicitly:

```sh
security find-identity -v -p codesigning
COPU_SIGNING_IDENTITY="Apple Development: Your Name (TEAMID)" ./build.sh --run
```

This project does not currently publish Developer ID-signed or notarized
binaries.

## Usage

- **Three-finger tap** the trackpad → snippet panel appears at the cursor.
  Tap again (or click elsewhere) to dismiss it.
- **Type to search** — the search field is already focused; matching ranks title
  prefixes first, then title matches, then content matches.
- **Enter** copies the selected result (top match by default); **↑/↓** move the
  selection; **⌘1–⌘9** copy by visible position; clicking a row works too.
- **Esc** clears the search; when the search is already empty, it closes the panel.
- **Auto-paste** is on by default: copying a snippet immediately pastes it into
  the app you were in (needs the one-time Accessibility grant — see below). Turn
  it off via **menu bar icon → Auto-Paste on Copy** to get copy-only behavior.
- **Menu bar icon → Edit Snippets…** to add, edit, delete, and reorder snippets.
- **Menu bar icon → Start at Login** to have Copu always running.

Snippets are stored in `~/Library/Application Support/Copu/snippets.json`.

## Privacy and local data

Copu works entirely offline: there is no analytics, telemetry, update checker,
or network communication. Raw trackpad frames are evaluated in memory and are
never recorded. Snippets are plaintext on the local Mac, stored with owner-only
permissions (`0600`); the containing directory uses `0700` permissions.

Selecting a snippet writes its text to the system clipboard. When auto-paste is
enabled, Copu also sends Command-V through macOS Accessibility APIs. If the
snippet file becomes unreadable, Copu preserves the original as
`snippets.corrupt-<timestamp>-<id>.json`, restores neutral starter snippets, and
shows where the backup was saved.

## Auto-paste and Accessibility

Synthesizing the paste keystroke requires macOS's **Accessibility** permission.
Copu asks at launch while auto-paste is enabled; grant it under System
Settings → Privacy & Security → Accessibility. Until granted, copying still
works — you just ⌘V yourself.

An ad-hoc signature can change identity after a rebuild, so macOS may require
you to remove the old Copu entry from Accessibility with the − button and grant
permission again. Set `COPU_SIGNING_IDENTITY` as shown above to use a stable
identity that already exists in your keychain. The build never creates or
unlocks a keychain and contains no signing password.

## If the gesture doesn't fire

1. **Permission** — macOS may require Input Monitoring for trackpad utilities.
   System Settings → Privacy & Security → Input Monitoring → add/enable `Copu.app`
   (the menu bar menu shows a shortcut when Copu detects no touch data). Relaunch
   Copu after granting.
2. **Conflicting system gestures** — if System Settings → Trackpad → Point & Click →
   "Look up & data detectors" is set to *Tap with Three Fingers*, both actions fire;
   set it to *Force Click with One Finger* (the default) or off. Likewise
   "three-finger drag" (Accessibility → Pointer Control → Trackpad Options) swallows
   three-finger touches.
3. **After sleep/wake** — the private touch stream dies when the Mac sleeps. Copu
   restarts its listeners automatically on wake, and a watchdog restarts them if
   the pointer is moving but no touch data arrives. If the gesture ever goes
   quiet anyway, use **menu bar icon → Restart Gesture Listener**.
4. **Diagnose** — run the probe and touch the trackpad; it prints raw finger counts
   and detected taps:

   ```sh
   ./build/Copu.app/Contents/MacOS/Copu --probe
   ```

## How it works

Global three-finger detection uses the private `MultitouchSupport.framework`
(a technique used by other trackpad utilities), reading raw touch frames: three
fingers down and up within 0.4 s with < 5 % movement = tap. A tap toggles a
non-activating `NSPanel` (Spotlight-style) so your current app keeps focus.

This is unsupported private API: Copu is not App-Store-able, and the gesture may
break in a future macOS release. The bridge's provenance and historical
interoperability references are documented in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

## Development

Run the test suite and a strict release build with:

```sh
swift test
swift build -c release -Xswiftc -warnings-as-errors
```

See [CONTRIBUTING.md](CONTRIBUTING.md) for development expectations,
[SECURITY.md](SECURITY.md) for private vulnerability reporting and the threat
model, and [ARTWORK.md](ARTWORK.md) for the original icon's provenance.

## License

Copu is open source under the [MIT License](LICENSE).
