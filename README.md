# MacDisplay

A native macOS menu bar display manager (Swift/SwiftUI/AppKit) inspired by SwitchResX and BetterDisplay. Designed for Apple Silicon Macs with custom HiDPI scaling (such as **2048 × 1152 HiDPI** on 1440p external monitors), instant virtual HiDPI displays, global keyboard shortcuts, and external display connect/disconnect automation.

## Features

- **Menu Bar Display Control**
  - View all connected displays (built-in, external, and virtual) with status badges (`Main`, `HiDPI`, refresh rate, rotation, `Off`, `Virtual`).
  - Quick power-mode segmented switcher (`All On` / `External Only` / `Built-in Only`) when both built-in and external displays are connected.
  - Inline display on/off toggles with a built-in safety invariant preventing the last active physical display from being turned off.
  - Expandable resolution switcher (HiDPI-focused by default, with LoDPI toggle and refresh rate submenu), `Set Main`, and `Unmirror`.
- **Custom HiDPI Resolutions (Two Approaches)**
  - **Native Display Overrides (Recommended — Full Refresh Rate & HDR):** Generates Apple Silicon 12-byte big-endian `scale-resolutions` override plists under `/Library/Displays/Contents/Resources/Overrides/DisplayVendorID-<hex>/DisplayProductID-<hex>` with one-click presets including **`2048 × 1152 HiDPI`**, aspect-ratio matching, live status detection, and native macOS admin prompt installation.
  - **Instant Virtual HiDPI Screens (`CGVirtualDisplay` — No Admin / No Reboot):** Creates virtual HiDPI framebuffers on demand and optionally mirrors them to a physical display. Automatically unmirrored and torn down on quit.
- **Global Keyboard Shortcuts & Automation**
  - Global Carbon hotkeys customizable via native key-capture recorder fields, plus per-display toggle shortcuts.
  - Floating translucent HUD overlay feedback on shortcut actions.
  - Optional automation to turn off the built-in display when an external monitor connects, and a **Safety Net** (enabled by default) that automatically restores the built-in screen when all external displays disconnect.
  - Optional auto-apply preferred resolution per monitor, optional 15-second confirmation countdown before keeping mode changes, and Launch at Login (`SMAppService`).

## Default Global Shortcuts

| Shortcut | Action                                                          |
| -------- | --------------------------------------------------------------- |
| `⌃⌥⌘B`   | Toggle Built-in Display on/off                                  |
| `⌃⌥⌘E`   | Toggle External Displays on/off                                 |
| `⌃⌥⌘D`   | Cycle Power Mode (`All On` → `External Only` → `Built-in Only`) |
| `⌃⌥⌘R`   | **Emergency Rescue:** Re-enable all displays                    |

All shortcuts can be customized or cleared in **Settings → Shortcuts**.

## Build & Run

Requires macOS 14+ and Xcode Command Line Tools (Swift 6+).

```bash
# Run unit tests (safe — never modifies live display settings)
swift test

# Build signed app bundle at build/MacDisplay.app
chmod +x scripts/build-app.sh
./scripts/build-app.sh

# Launch the menu bar app
open build/MacDisplay.app
```

Pass `--debug` to `./scripts/build-app.sh --debug` for a debug build.

## Custom HiDPI Workflow (`2048 × 1152 HiDPI`)

1. Open **MacDisplay** from the menu bar and click **Custom HiDPI…**.
2. Select your external display (for example, `DELL S2721DGF`).
3. Under **Quick HiDPI Presets**, click **`2048 × 1152`** (or enter custom dimensions and click **Add**).
4. Click **Install Override (Admin)…** and authorize the macOS prompt.
5. Because macOS caches display override plists, click **Cycle Display**, unplug/replug the cable, or reboot to activate the new native HiDPI mode.
6. Alternatively, toggle a **Virtual HiDPI Screen** in the lower section for instant HiDPI without admin rights or a reboot.

## Troubleshooting

- **Stuck with a screen turned off:** Press **`⌃⌥⌘R`** to re-enable all physical displays, or disconnect all external monitors (the safety net automatically turns the built-in display back on).
- **Remove a custom override manually:** Click **Remove Override** in **Settings → Custom HiDPI**, or remove its folder under `/Library/Displays/Contents/Resources/Overrides/` with `sudo rm -rf /Library/Displays/Contents/Resources/Overrides/DisplayVendorID-<hex>`.
- **Private API note:** MacDisplay uses dynamic lookups for SkyLight display power control (`SLSConfigureDisplayEnabled` / `CGSGetDisplayList` / `SLSCopyDisplayInfoDictionary`) and `CGVirtualDisplay` via Objective-C runtime reflection, so it is intended for direct local/GitHub/Homebrew distribution rather than the Mac App Store.
