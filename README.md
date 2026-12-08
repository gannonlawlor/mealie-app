<div align="center">

<img src="docs/branding/extension-icon-rounded.png" width="108" height="108" alt="Cocotte app icon" />

<h1>Cocotte</h1>

<p><strong>A native iOS &amp; Android companion for self-hosted <a href="https://mealie.io">Mealie</a> — or a standalone offline cookbook.</strong></p>

<p>
  <img src="https://img.shields.io/badge/iOS-17%2B-EC5A1F?style=flat-square&logo=apple&logoColor=white" alt="iOS 17+" />
  <img src="https://img.shields.io/badge/Android-8.0%2B-3DDC84?style=flat-square&logo=android&logoColor=white" alt="Android 8.0+" />
  <img src="https://img.shields.io/badge/UI-SwiftUI%20%26%20Compose-2B211B?style=flat-square" alt="SwiftUI and Jetpack Compose" />
  <img src="https://img.shields.io/badge/Extension-Chrome%20%7C%20Firefox%20%7C%20Safari-C44318?style=flat-square" alt="Browser Extension" />
</p>

<p>
  <a href="#features">Features</a> &nbsp;&middot;&nbsp;
  <a href="#screenshots">Screenshots</a> &nbsp;&middot;&nbsp;
  <a href="#custom-app-icons">Custom Icons</a> &nbsp;&middot;&nbsp;
  <a href="#browser-extension">Browser Extension</a> &nbsp;&middot;&nbsp;
  <a href="#getting-started">Getting Started</a> &nbsp;&middot;&nbsp;
  <a href="#development">Development</a>
</p>

<br />

<img src="docs/screenshots/hero-showcase.png" width="880" alt="Cocotte on iOS and Android showing Recipes, Recipe Detail, and Custom App Icons" />

</div>

<br />

> **Note:** Cocotte is an independent companion client for [Mealie](https://mealie.io) and is not affiliated with the official Mealie project.

---

## Features

| | |
| :--- | :--- |
| **Standalone or Self-Hosted** | Connect to your own Mealie server or choose **Use Without Server** to keep recipes stored locally on your device. |
| **Save Recipes Anywhere** | Import from any recipe URL, capture directly from the iOS/Android share sheet, or save in one click with the browser extension. |
| **Built for the Kitchen** | Distraction-free recipe view with keep-screen-awake mode, offline caching, full editing, print &amp; PDF export, and light/dark themes. |
| **Meal Planning &amp; Shopping** | Plan your week and manage Mealie shopping lists — long-press any ingredient to add it straight to your grocery list or offline queue. |
| **Apple &amp; Android Native** | Built separately in **SwiftUI** and **Jetpack Compose** with adaptive phone, tablet, and foldable split views, plus optional iCloud sync and Reminders on iOS. |
| **Custom App Icons** | Switch between 6 enamel icon colors in Settings, with iOS Dark/Tinted variants and Android Material You monochrome support. |

---

## Screenshots

### iOS

<table>
  <tr>
    <td align="center" width="25%">
      <img src="docs/screenshots/iphone-recipes.png" width="215" alt="iOS Recipes list" /><br />
      <sub><strong>Recipes</strong></sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/iphone-recipe-detail.png" width="215" alt="iOS Recipe Detail" /><br />
      <sub><strong>Recipe Detail</strong></sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/iphone-meal-plan.png" width="215" alt="iOS Meal Plan" /><br />
      <sub><strong>Meal Plan</strong></sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/iphone-settings.png" width="215" alt="iOS Settings and App Icon picker" /><br />
      <sub><strong>Settings &amp; Icons</strong></sub>
    </td>
  </tr>
</table>

### Android

<table>
  <tr>
    <td align="center" width="25%">
      <img src="docs/screenshots/android-recipes.png" width="215" alt="Android Recipes list" /><br />
      <sub><strong>Recipes</strong></sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/android-recipe-detail.png" width="215" alt="Android Recipe Detail" /><br />
      <sub><strong>Recipe Detail</strong></sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/android-meal-plan.png" width="215" alt="Android Meal Plan" /><br />
      <sub><strong>Meal Plan</strong></sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/android-settings.png" width="215" alt="Android Settings and App Icon picker" /><br />
      <sub><strong>Settings &amp; Icons</strong></sub>
    </td>
  </tr>
</table>

---

## Custom App Icons

Switch your home screen icon anytime from **Settings &rarr; App Icon** on both iOS and Android:

<p align="center">
  <img src="docs/screenshots/custom-icons-showcase.png" width="880" alt="Six custom Cocotte enamel icon colorways: Flame, Sage, Cerise, Cobalt, Porcelain, and Obsidian" />
</p>

---

## Browser Extension

Save recipes to your Mealie server while browsing on desktop or mobile with the companion extension for **Chrome**, **Firefox**, and **Safari**. See the [extension setup guide](extension/README.md) for installation and build steps.

---

## Getting Started

1. Launch **Cocotte** on **iOS 17+** or **Android 8.0+**.
2. Choose **Use Without Server** to keep recipes on your device (with optional iCloud sync on iOS), or enter your Mealie server URL and sign in.
3. Import recipes from websites, share links from your browser, plan meals, and build shopping lists.

> Server sign-in currently uses email and password authentication against Mealie v2 APIs.

---

## Development

Both platforms live in this monorepo and share feature parity:

- **iOS (`ios/`):** Native SwiftUI app + Share Extension + SPM package (`MealieApp`, `MealieUI`, `MealieModel`).
  ```sh
  # Open in Xcode (select the "MealieApp App" scheme)
  open ios/Darwin/MealieApp.xcodeproj

  # Run iOS model & snapshot tests
  cd ios && xcodebuild test -scheme mealie-app-Package \
    -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
  ```
- **Android (`android/`):** Native Kotlin + Jetpack Compose + Material 3 (SDK 36, JDK 17).
  ```sh
  # Build debug APK and run unit tests
  cd android && ./gradlew :app:assembleDebug test
  ```

<details>
<summary><strong>More guides &amp; documentation</strong></summary>

- [iOS snapshot test guide](ios/Tests/MealieUISnapshotTests/README.md)
- [Android screenshot test guide](android/app/src/test/java/com/jackabee/mealie/screenshots/README.md)
- [Android release guide](docs/ANDROID_RELEASE.md)
- [Branding &amp; icon export pipeline](docs/branding/README.md)
- [Browser extension guide](extension/README.md)

</details>

---

<p align="center">
  <a href="https://github.com/gannonlawlor/mealie-app/issues">Report an Issue</a> &nbsp;&middot;&nbsp;
  <a href="docs/SUPPORT.md">Troubleshooting</a> &nbsp;&middot;&nbsp;
  <a href="docs/PRIVACY.md">Privacy Policy</a>
</p>
