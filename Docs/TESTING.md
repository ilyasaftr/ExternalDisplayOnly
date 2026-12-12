# Hardware and OS Validation

Run `./Scripts/validate.sh`, install the generated app in `/Applications`, and record the Mac model, OS build, monitor model, cable or adapter, and result for every run. Repeat this matrix on macOS 15 Sequoia and macOS 26 Tahoe before claiming both as hardware-tested.

## Safe baseline

- [ ] First launch asks about Launch at Login; automation mode can be changed from the menu.
- [ ] No display changes occur before a physical external display connects.
- [ ] If soft disconnect is unavailable, status is **Unavailable** and the app performs no display mutation.
- [ ] Launch-at-login status matches System Settings.
- [ ] The built-in display is classified as `builtIn`.

## Physical display classification

Test direct USB-C or Thunderbolt and HDMI or USB-C-to-HDMI where available.

- [ ] A wired physical monitor is `physicalExternal`.
- [ ] AirPlay does not trigger automation.
- [ ] Sidecar does not trigger automation.
- [ ] DisplayLink does not trigger automation.
- [ ] A virtual or dummy display does not trigger automation.
- [ ] Unknown metadata fails closed and leaves the built-in display active.

## Soft-disconnect activation

- [ ] Connecting one physical monitor soft-disconnects the built-in panel.
- [ ] Status shows **Active**.
- [ ] The built-in display disappears from the active display list.
- [ ] Windows migrate to the external display.
- [ ] The pointer cannot enter a separate built-in desktop.
- [ ] A second physical monitor remains an extended desktop.
- [ ] Repeated display callbacks do not reapply or flicker.
- [ ] The app never disables the only active display.

## Restoration

- [ ] Disconnecting the final wired monitor reconnects the built-in display.
- [ ] Quit reconnects before terminating.
- [ ] Quit is cancelled when reconnect verification is forced to fail.
- [ ] Resolution and scaling remain usable after reconnect.
- [ ] Arrangement is preserved where macOS retains the same display configuration.

## Sleep and wake

- [ ] Sleep and wake with the monitor attached keeps the intended external-only state.
- [ ] Sleep, disconnect the external display, and wake reconnects the built-in panel.
- [ ] Repeated wake and display callbacks settle without flicker.

## Crash recovery

- [ ] Force-terminate during soft disconnect, then relaunch: startup recovery reconnects the panel before automation starts.
- [ ] Recovery works when the built-in panel is absent from the standard inventory.
- [ ] Identity rediscovery through the all-display list reconnects the correct panel.
- [ ] Saved runtime ID recovery works when identity lookup returns no match.
- [ ] A forced reconnect or verification failure retains the recovery snapshot.
- [ ] Successful recovery clears the schema-3 snapshot.

## Runtime symbol gate

- [ ] The app starts without missing-symbol crashes.
- [ ] At least one of `CGSConfigureDisplayEnabled` or `SLSConfigureDisplayEnabled` resolves.
- [ ] At least one of `CGSGetDisplayList` or `SLSGetDisplayList` resolves.
- [ ] Missing configure symbols produce **Unavailable** with no mutation.
- [ ] CoreDisplay metadata is available; otherwise uncertain wired displays remain safely unknown.

## Lifecycle

- [ ] Launch with a wired monitor already connected reconciles correctly.
- [ ] Rapid connect and disconnect events settle to the final physical state.
- [ ] Log out and back in launches the installed app and reconciles.
- [ ] Explicit restore remains safe and idempotent when no session exists.
- [ ] Normal application Quit leaves the built-in panel active.

## Hardware matrix

| Scenario | macOS 15 Sequoia | macOS 26 Tahoe |
|---|:---:|:---:|
| Configure symbol resolves | ☐ | ☐ |
| All-display-list symbol resolves | ☐ | ☐ |
| Soft disconnect with one external | ☐ | ☐ |
| Reconnect after external disconnect | ☐ | ☐ |
| Sleep/wake while disconnected | ☐ | ☐ |
| Crash recovery | ☐ | ☐ |
| App Quit recovery | ☐ | ☐ |
| Hot-unplug recovery | ☐ | ☐ |
| Multiple physical externals | ☐ | ☐ |
| AirPlay, Sidecar, DisplayLink, and virtual displays ignored | ☐ | ☐ |


## Manual override, recovery, and session scope

Verified on the maintainer's Mac on 2026-12-12 after the v0.2 P0 fixes
(PR #10): pause until undock, ⌃⌥⌘P hotkey, Off/Automatic modes,
Restore built-in display now, retry recovery, session-scoped restore,
keyboard backlight save/restore, and Launch at Login consent all work
as expected.
