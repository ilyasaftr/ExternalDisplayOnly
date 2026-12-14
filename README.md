<p align="center"><img src="assets/banner.png" alt="External Display Only — built-in screen off, external display on"></p>

# External Display Only

<p align="center"><a href="https://ilyasaftr.github.io/ExternalDisplayOnly/">ilyasaftr.github.io/ExternalDisplayOnly</a></p>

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

> **Requirements:** A MacBook Air or MacBook Pro (Intel or Apple Silicon) on macOS 10.15 or later, with a wired external display (HDMI, DisplayPort, Thunderbolt, or USB-C). This app is made for MacBook only.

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

- **macOS 10.15 or later** deployment target, Intel and Apple Silicon (universal binary)
- On base M3 MacBooks (MacBook Air and 14-inch MacBook Pro with the plain M3 chip, not M3 Pro or Max), reconnecting the built-in display after a soft-disconnect may require a restart, so the app asks for your approval before turning it off there
- AirPlay, Sidecar, DisplayLink, and virtual displays are ignored. Only physical wired displays trigger automation.
- Made for MacBook only. Desktop Macs (Mac mini, Studio, Pro) and iMac are not supported, since there is no built-in display and keyboard backlight to turn off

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
