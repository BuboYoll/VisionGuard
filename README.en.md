# VisionGuard

[中文](README.md) | **English**

A macOS eye-care app that helps people who spend long hours in front of a screen protect their vision.

## Features

- **Break reminders** — prompts you to look into the distance at configurable intervals to relieve ciliary muscle fatigue.
- **Blink reminders** — uses the camera to monitor your blink rate and gently fades the screen edges to remind you to blink when the rate drops, helping prevent dry-eye symptoms. Built on top of [BlinkMore](https://github.com/oxremy/BlinkMore) with added support for external cameras (e.g. an iPhone connected via Continuity Camera).
- **Forward-head-posture reminders** — after calibrating your good sitting posture, uses the camera to detect when you crane your head toward the screen and pulses the screen edges in a distinct color until you sit back. Reuses the blink-detection face data, so it adds no extra power cost.

> Note: the adaptive color-temperature feature from early versions has been removed (the Gamma API it relied on is incompatible with the App Store sandbox). Use the built-in Night Shift or [f.lux](https://justgetflux.com/) instead.

## Requirements

- macOS 14.0 or later
- Apple Silicon (M1/M2/M3/M4)

## Installation

1. Download the latest `VisionGuard-x.y.dmg` from [Releases](../../releases).
2. Open the DMG and drag `VisionGuard.app` into the `Applications` folder.
3. **First launch**: in `Applications`, **right-click** VisionGuard → **Open** → click **Open** again in the dialog.

> ⚠️ This release is not yet notarized by Apple, so Gatekeeper requires a one-time bypass on first launch. This is expected.
>
> If you see "VisionGuard is damaged and can't be opened", run the following in Terminal to remove the quarantine attribute:
>
> ```bash
> xattr -dr com.apple.quarantine /Applications/VisionGuard.app
> ```

## Permissions

On first launch, macOS will ask for **camera access** — required for blink detection. All image processing happens locally on your device; no data is ever uploaded.

## Building from Source

```bash
git clone <this-repo-url>
cd VisionGuard
open VisionGuard.xcodeproj
```

In Xcode: Scheme → Edit Scheme → set Run configuration to **Release** → Product → Archive → Distribute App → Custom → Copy App.

## License

[Apache License 2.0](LICENSE)
