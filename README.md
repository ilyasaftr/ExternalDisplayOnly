<p align="center"><img src="Config/AppIcon-source.jpg" width="128"></p>

# External Display Only

**Use your MacBook with an external display. Built-in screen off, keyboard backlight dimmed.**

When you're docked to an external display, the built-in display and keyboard backlight often stay lit for nothing. Those lights have a finite life: high-power white LEDs are often rated around 30,000 to 50,000 hours to 70% brightness (L70) in [U.S. Department of Energy data](http://large.stanford.edu/courses/2024/ph240/garcia-c2/docs/eere-sep09.pdf), so every idle hour shortens that lifespan for no reason. This app turns them off when you dock and restores them when you undock, so the hardware you actually look at stays brighter, longer.

<p align="center">
  <img src="assets/menu.png" alt="Menu bar status menu" width="360">
</p>

---

## Download

[![GitHub Release](https://img.shields.io/github/v/release/ilyasaftr/ExternalDisplayOnly?style=flat-square&label=Download&color=green)](https://github.com/ilyasaftr/ExternalDisplayOnly/releases/latest)

```sh
brew install --cask ilyasaftr/externaldisplayonly/external-display-only
```

> **Requirements:** macOS 10.15 or later deployment target (hardware validation on macOS 15 and 26 is tracked in [Docs/TESTING.md](Docs/TESTING.md)), Intel or Apple Silicon Mac with a built-in display and a wired external display (HDMI, DisplayPort, Thunderbolt, or USB-C).

## Features

- **Soft-disconnects the built-in display** when a wired external display is plugged in. Windows move to the external display and the built-in panel goes dark.
- **Restores automatically** when the external display is disconnected. Built-in display and keyboard backlight return to their previous state. The display change is scoped to your login session, so logging out or restarting always brings the built-in display back, and transient failures retry automatically.
- **Manual override** — need the built-in display while docked? Choose **Paused until undock** in the menu (or press ⌃⌥⌘P), turn automation **Off**, or use **Restore built-in display now** to reconnect it immediately in any state.
- **Turns off the keyboard backlight** while the external display is active. Toggleable from the menu.
- **Launch at Login** — optional; the app asks on first launch and respects changes you make in System Settings.

## Install

1. Download `External Display Only-*.dmg` from the [latest release](https://github.com/ilyasaftr/ExternalDisplayOnly/releases)
2. Open the DMG and drag the app to **Applications**
3. Launch **External Display Only** from Applications
4. The app lives in your menu bar. Look for the monitor icon.

> **First launch?** The app is not notarized, so macOS may block it as an unidentified developer.
>
> **Option A:** Open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway** next to the External Display Only message, then confirm. (On macOS 14 and earlier, right-click the app in Applications, choose **Open**, then click **Open** again in the dialog.)
>
> **Option B:** Clear the quarantine flag in Terminal, then open the app normally:
>
> ```sh
> xattr -cr "/Applications/External Display Only.app"
> ```

## Compatibility

- **macOS 10.15 or later** deployment target, Intel and Apple Silicon (universal binary); hardware validation tracked in Docs/TESTING.md
- On base M3 Macs, reconnecting the built-in display may require a restart, so the app asks for your approval before turning it off there
- AirPlay, Sidecar, DisplayLink, and virtual displays are ignored. Only physical wired displays trigger automation.
- On desktop Macs (Mac mini, Studio, Pro), keyboard backlight control is unavailable and shows "(unavailable)" in the menu

## For developers

```sh
# Clone and build
git clone https://github.com/ilyasaftr/ExternalDisplayOnly.git
cd ExternalDisplayOnly
swift build
swift test

# Build the app bundle
./Scripts/build-app.sh

# Install locally
ditto "dist/External Display Only.app" "/Applications/External Display Only.app"

# Package a DMG for distribution
./Scripts/package-dmg.sh
```

Requires Xcode or Command Line Tools with Swift 6.
