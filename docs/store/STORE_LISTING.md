# Store Listing Copy & Asset Guide

Ready-to-paste metadata and asset checklist for **Apple App Store Connect** and **Google Play Console**.

---

## Asset Inventory

All PNGs under `docs/store/` are **opaque (`hasAlpha: no`)**, sRGB, and exported at exact store specifications by running `python3 scripts/export-store-assets.py`.

### Apple App Store (`docs/store/app-store/`)
- **App Icon:** `app-icon-1024x1024.png` (`1024 × 1024 px`)
- **iPhone 6.9" Display** *(primary slot; scales automatically to 6.7", 6.5", 6.1")*: `iphone-6.9/01-recipes.png` – `05-mealie-or-local.png` (`1320 × 2868 px`)
- **iPad 13" Display** *(primary iPad slot)*: `ipad-13/01-recipes-and-detail.png` – `03-connect-or-offline.png` (`2064 × 2752 px`)

### Google Play Store (`docs/store/google-play/`)
- **App Icon:** `app-icon-512x512.png` (`512 × 512 px`)
- **Feature Graphic:** `feature-graphic-1024x500.png` (`1024 × 500 px`)
- **Phone Screenshots:** `phone/01-recipes.png` – `05-mealie-or-local.png` (`1080 × 1920 px`, 9:16)
- **7-inch & 10-inch Tablet Screenshots:** `tablet-10inch/01-recipes-and-detail.png` – `03-connect-or-offline.png` (`1920 × 1200 px`, 16:10)

---

## Apple App Store Connect Metadata

- **Name** *(26 / 30 chars)*:
  ```text
  Cocotte — Mealie Companion
  ```
- **Subtitle** *(29 / 30 chars)*:
  ```text
  Self-Hosted Recipes & Planner
  ```
- **Promotional Text** *(157 / 170 chars)*:
  ```text
  Cook from your own Mealie server or keep recipes privately offline. Import from any URL, plan weekly meals, build shopping lists, and print clean recipe PDFs.
  ```
- **Keywords** *(98 / 100 chars)*:
  ```text
  mealie,recipe manager,cookbook,self-hosted,meal planner,grocery list,shopping list,offline recipes
  ```
- **Primary Category:** Food & Drink
- **Secondary Category:** Utilities
- **Support URL:** `https://github.com/gannonlawlor/mealie-app/blob/main/docs/SUPPORT.md`
- **Privacy Policy URL:** `https://github.com/gannonlawlor/mealie-app/blob/main/docs/PRIVACY.md`

---

## Google Play Console Metadata

- **App Name** *(26 / 30 chars)*:
  ```text
  Cocotte — Mealie Companion
  ```
- **Short Description** *(78 / 80 chars)*:
  ```text
  Native Mealie companion & offline cookbook for recipes, meal plans, groceries.
  ```
- **Category:** Food & Drink
- **Privacy Policy URL:** `https://github.com/gannonlawlor/mealie-app/blob/main/docs/PRIVACY.md`

---

## Full Description (Both Stores)

```text
Cocotte is a fast, native recipe app built for the kitchen. Connect to your own self-hosted Mealie server — or use Cocotte standalone to keep your favorite recipes privately on your device.

CAPTURE RECIPES FROM ANYWHERE
• Import recipes from virtually any website with a single URL.
• Send recipes straight from your browser using your phone's Share menu.
• Create and edit recipes with structured ingredients, step-by-step instructions, prep/cook times, categories, tags, and photos.

BUILT FOR COOKING, NOT SCROLLING
• Clean, distraction-free recipe layout designed for the kitchen.
• Keep Screen Awake mode prevents your phone from dimming mid-recipe.
• Save recipes for offline access when cooking without Wi-Fi.
• Print or share clean recipe PDFs with clickable source links.

MEAL PLANNING & SHOPPING LISTS (WITH MEALIE)
• Plan breakfasts, lunches, dinners, and snacks across your week.
• Manage your household's Mealie shopping lists in real time.
• Long-press any recipe ingredient to add it straight to a grocery list — or queue items offline to upload later.
• Optional Apple Reminders integration and iCloud sync on iOS.

NATIVE ON EVERY DEVICE
• Light and dark themes with adaptive layouts for iPhone, iPad, Android phones, foldables, and tablets.
• Optional custom app icon colors available in Settings.

NOTES
• Cocotte is an independent companion client for Mealie (mealie.io) and is not affiliated with the official Mealie project.
• Server sign-in currently supports Mealie v2 email and password authentication.
```

---

## What's New (v1.1.26)

```text
• Renamed to Cocotte — Mealie Companion with a new app icon.
• Added selectable app icon colors in Settings.
• Updated sign-in and sidebar screens across iOS and Android.
```
