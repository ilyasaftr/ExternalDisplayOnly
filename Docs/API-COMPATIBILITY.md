# API Compatibility

## macOS version floor

The deployment target is **macOS 10.15** (Catalina) — set by the Swift 6 concurrency runtime. Every API the app uses predates this floor.

### Features that degrade on older macOS

| Feature | Minimum without guard | Behavior on older macOS |
|---|---|---|
| Launch at Login (`SMAppService`) | macOS 13.0 | Menu item hidden. `#available` guard prevents calls. |
| SF Symbols icon (`display.2`) | macOS 11.0 | Falls back to a programmatically-drawn monitor glyph. |

## API provenance

Every private symbol is resolved at runtime via `dlopen`/`dlsym` — if a symbol is missing, the app reports **Unavailable** and does not mutate any hardware state. Nothing is linked at compile time to private frameworks.

| Feature | API | Framework | Type | Introduced | Max verified |
|---|---|---|---|---|---|
| Soft-disconnect display | `CGSConfigureDisplayEnabled` | CoreGraphics | Private | macOS 10.10 | macOS 26 SDK |
| Soft-disconnect display | `SLSConfigureDisplayEnabled` | SkyLight | Private | macOS 10.12 | macOS 26 SDK |
| All-display enumeration | `CGSGetDisplayList` | CoreGraphics | Private | macOS 10.10 | macOS 26 SDK |
| All-display enumeration | `SLSGetDisplayList` | SkyLight | Private | macOS 10.12 | macOS 26 SDK |
| Display metadata | `CoreDisplay_DisplayCreateInfoDictionary` | CoreDisplay | Private | macOS 10.15 | macOS 26 SDK |
| Keyboard brightness | `KeyboardBrightnessClient` | CoreBrightness | Private | macOS 10.13 | macOS 26 SDK |
| Display enumeration | `CGGetOnlineDisplayList`, etc. | CoreGraphics | Public | macOS 10.0 | ∞ |
| Display events | `CGDisplayRegisterReconfigurationCallback` | CoreGraphics | Public | macOS 10.0 | ∞ |
| Menu bar UI | `NSStatusBar`, `NSMenu`, `NSMenuItem` | AppKit | Public | macOS 10.0 | ∞ |
| Launch at Login | `SMAppService` | ServiceManagement | Public | macOS 13.0 | ∞ |

**Note:** `CGS` and `SLS` are NOT a rename — they coexist in parallel frameworks (`CGS` in CoreGraphics, `SLS` in SkyLight). Both are still present in the macOS 26 SDK stubs. `CoreDisplay_DisplayCreateInfoDictionary` replaced the older `CoreDisplay_IODisplayCreateInfoDictionary` (10.12–10.14) in macOS 10.15.

## Keyboard brightness

`KeyboardBrightnessClient` (CoreBrightness) is present on all Macs with a built-in keyboard backlight (MacBook Pro, MacBook Air). It is absent on desktop Macs (Mac mini, Studio, Pro), where the menu item shows "(unavailable)" and is greyed out.

## Risk

The private APIs have been stable since macOS 10.10–10.15. They are still present through the macOS 26 SDK and no removals are known through macOS 27 beta. However, they are undocumented and Apple could remove or rename them at any time. The app's runtime detection means a missing symbol produces an **Unavailable** status rather than a crash.
