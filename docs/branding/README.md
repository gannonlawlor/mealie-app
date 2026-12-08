# Cocotte icon system

Approved design (**A1 — Distilled Enamel Cocotte**): a minimalist top-down
enameled cast-iron Dutch oven with a stepped lid plateau, pill-loop side handles,
and a satin center knob. The app name is not embedded in the icon.

## Generating assets

Run `python3 scripts/export-icons.py` from any directory on macOS (uses headless
Google Chrome to render vector SVG masters and `/usr/bin/swift` CoreGraphics for
Lanczos resizing and opaque iOS PNG export — no third-party Python packages
required).

## Colorways (user-selectable in Settings -> App Icon)

All 6 enamel colorways live in `docs/branding/variants/` and are exported across
iOS (`Assets.xcassets`), Android (`mipmap-*` + `<activity-alias>`), and in-app
preview thumbnails:

| ID | Name | iOS Asset | Android Launcher |
|---|---|---|---|
| `flame` *(default)* | **Flame** | `AppIcon` | `ic_launcher` |
| `sage` | **Sage** | `AppIconSage` | `ic_launcher_sage` |
| `cerise` | **Cerise** | `AppIconCerise` | `ic_launcher_cerise` |
| `cobalt` | **Cobalt** | `AppIconCobalt` | `ic_launcher_cobalt` |
| `porcelain` | **Porcelain** | `AppIconPorcelain` | `ic_launcher_porcelain` |
| `obsidian` | **Obsidian** | `AppIconObsidian` | `ic_launcher_obsidian` |

- **iOS:** Each colorway includes opaque 1024px default, dark, and grayscale
  tinted assets, compiled via `ASSETCATALOG_COMPILER_INCLUDE_ALL_APPICON_ASSETS = YES`.
- **Android:** Each colorway includes adaptive background, transparent foreground,
  monochrome (Material You), and legacy launcher layers across `mdpi`–`xxxhdpi`,
  toggled via `<activity-alias>` entries in `AndroidManifest.xml`.
- **Browser extensions:** `extension-icon-rounded.png` (Flame) is exported at
  16/32/48/128px for Chrome/Firefox/Safari extensions plus macOS Safari app sizes.
