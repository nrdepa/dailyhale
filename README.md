# Dailyhale

Food, water, fitness and mind in one free app for iPhone, iPhone Duo and iPad. No ads, no subscription.
All AI runs through Apple Intelligence, on device by default, so there are no server costs.

## What it does

| Area | Highlights |
| --- | --- |
| **Food** | Log by text, voice, photo, barcode or nutrition label. Apple Intelligence splits meals into items with everyday amounts ("2 large eggs", "1 bowl"), then Dailyhale matches each item to USDA data and converts units using USDA measured portion weights. 12,322 foods, including 168 Dailyhale recipes for Indian and world dishes (Hyderabadi, Kolkata and Lucknowi biryani, dal makhani, dosa, pani puri, laksa, jollof and more) with ingredient lists. Common alternate spellings work (biriyani, daal, idly, murgh). Worldwide packaged foods come from Open Food Facts. |
| **Water** | WaterMinder-style hydration: 12 drink types with hydration factors, cup sizes, a body that fills with animated water (Metal shader, tilt to slosh), streaks, a 7-day chart, and reminders that pause once you reach your goal. |
| **Fitness** | Activity from Apple Health (steps, Move, exercise minutes, distance). Five built-in plans (gym, fat loss, push pull legs, home and bodyweight, daily yoga), with a recommendation for your goal. Adjust one day, rearrange this week, or customize the whole plan. A Gym Guide explains each piece of equipment with step-by-step exercises, sets, reps and rest. Live workouts track sets and rest and save to Apple Health. |
| **Mind** | Breathe sessions (saved as Mindful Minutes), State of Mind logging (saved to Health), sleep from last night, weekly mindful minutes. |
| **Plan and trends** | Mifflin-St Jeor targets with safe floors, adaptive maintenance from your weight trend, macros, fasting with a Live Activity, weight and calorie trends, an on-device coach. |
| **Apple ecosystem** | Apple Health two-way sync, Siri and Shortcuts, widgets, Control Center and Dynamic Island. Data stays on device (no iCloud sync, per App Review Guideline 5.1.3). |
| **Design** | iOS 27 Liquid Glass, system colors, SF Symbols, large titles, five tabs on iPhone with a sidebar on iPad and the unfolded iPhone Duo, a "Welcome back" launch greeting, full-bleed backgrounds, Dark Mode, Dynamic Type and VoiceOver. |

## Requirements

- Xcode 27.2 or later with the Metal Toolchain component, and iOS or iPadOS 27.0 or later.
- Apple Intelligence (iPhone 15 Pro or later, iPad with M1 or later). Without it, search, barcodes and all tracking still work.

## Before shipping

1. In Xcode, set your Team, then make sure the App Groups (`group.app.dailyhale.shared`) and HealthKit capabilities are enabled.
2. Test Apple Intelligence and HealthKit on a real device.
3. Host `AppStore/PRIVACY.md` on a site you own, paste that URL in App Store Connect, and answer App Privacy as "Data Not Collected". Full steps are in `AppStore/Publishing.md`; listing text and screenshots are in `AppStore/Listing.md` and `AppStore/Screenshots/final`.
4. Credit USDA FoodData Central and Open Food Facts (ODbL) in the listing. Both are already credited in the app.

## Project layout

```
Dailyhale/           App (SwiftUI, SwiftData)
  AI/              Foundation Models schemas, tools, NutritionAI
  FoodDB/          SQLite FTS5 catalog, Open Food Facts client
  Features/        Today, Log, Search, Water, Fitness, Mind, Progress (Trends), Plan (Coach), Settings, Onboarding
  DesignSystem/    Components, brand mark, Metal shaders
  Health/          HealthKit sync
  Intents/         Siri and Shortcuts
Shared/            Code shared with widgets (models, math, store, theme)
DailyhaleWidgets/    Widgets, Control Center control, fasting Live Activity
DailyhaleTests/      Swift Testing suite
Tools/build-db/    Builds foods.sqlite from USDA data plus dishes.txt
```

## Adding dishes

Add a line to `Tools/build-db/dishes.txt`:

```
Dish | Cuisine | Serving | alternate names; spellings | ingredient grams, ingredient grams
```

Then rebuild the catalog:

```bash
python3 Tools/build-db/build_db.py --offline -v
```

## Data sources

- U.S. Department of Agriculture, Agricultural Research Service. FoodData Central (public domain).
- Open Food Facts product data, Open Database License (ODbL).

Dailyhale provides general wellness information, not medical advice.
