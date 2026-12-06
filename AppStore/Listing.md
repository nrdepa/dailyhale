# Dailyhale App Store Listing Kit

Written to follow Apple's App Store Marketing Guidelines (developer.apple.com/app-store/marketing/guidelines). Nothing here may say or imply that Apple endorses, partners with, or has featured Dailyhale unless that has actually happened. "Built for iPhone Duo" is fine because it describes what the app really does.

## Product page text

| Field | Limit | Text | Length |
| --- | --- | --- | --- |
| App name | 30 | Dailyhale: Health & Calories | 28 |
| Subtitle | 30 | Food, fitness, water and mind | 29 |
| Promotional text | 170 | The complete health and calorie app, built for iPhone Duo. Log meals by voice or photo, train with a plan, track water and breathe. Free, with no subscription. | 159 |
| Keywords | 100 | counter,tracker,diet,weight,loss,macro,workout,gym,fasting,protein,yoga,meal,planner,coach,nutrition | 100 |

Keywords don't repeat words already in the name or subtitle (Apple indexes those, and plurals match automatically). Promotional text can be changed any time without a new build, so use it for launches and seasonal pushes.

### Description

Dailyhale is the complete health and calorie app: food, fitness, water and mindfulness in one calm, simple place. Free, with no ads and no subscription.

BUILT FOR IPHONE DUO
• Unfold for your whole day at a glance: your calorie ring, meals, workouts and hydration side by side.
• Fold it, and everything fits the outer screen, ready for a quick log.
• Also designed for iPhone and iPad.

LOG ANY MEAL, YOUR WAY
• Type it, say it or snap a photo. Apple Intelligence turns "2 scrambled eggs, toast and a latte" into a full breakdown, matched to USDA nutrition data.
• 12,000+ foods from USDA FoodData Central, plus recipes for dishes from around the world.
• Scan barcodes and nutrition labels.
• Log in everyday amounts like "2 eggs" or "1 bowl", not just grams.
• Your usual foods come first, so breakfast takes one tap.

A PLAN THAT ADAPTS TO YOU
• A daily calorie and macro target that learns from your real weight trend.
• Intermittent fasting schedules from 12:12 to one meal a day, with reminders.

WORKOUTS FOR THE GEAR YOU HAVE
• Tell Dailyhale what equipment you have and it builds your plan around it: a full gym, a few dumbbells, or just a mat.
• Step-by-step guides for every machine, with sets, reps and rest timers.
• Strength, HIIT, yoga, Pilates and mobility.

WATER AND MIND
• A dozen drink types, and a body that fills as you hydrate. Drinks with calories count toward your day.
• Guided breathing, mood check-ins and sleep at a glance.

WORKS WITH APPLE HEALTH
• Saves food, water, workouts, mindful minutes and mood to Apple Health, and reads steps, activity and weight.

PRIVATE BY DESIGN
• AI runs on your device with Apple Intelligence. No account, no ads, no tracking. Your data stays on your device and in Apple Health.

Apple Intelligence features require a compatible device. Dailyhale provides general wellness information and is not medical advice.

### What's New (1.0)

Welcome to Dailyhale.

## Screenshots

All frames are ready in `AppStore/Screenshots/final/`, at the exact sizes App Store Connect asks for. They were captured from the real app with fictional demo data (Apple requires fictional data) and US units. To rebuild them after a design change, recapture into `raw/` and run `python3 Tools/screenshots/compose.py`.

| App Store Connect slot | Folder | Size | Frames |
| --- | --- | --- | --- |
| iPhone 6.9" (required, covers all iPhones) | `iphone-6.9` | 1320 x 2868 | 7 |
| iPhone Duo, unfolded | `duo-inner` | 2853 x 2007 | 4 |
| iPhone Duo, folded | `duo-outer` | 1398 x 2034 | 2 |
| iPad 13" (required for iPad) | `ipad-13` | 2064 x 2752 | 4 |

Upload order on iPhone (most people only see the first three in search):

| # | File | Caption |
| --- | --- | --- |
| 1 | 01-today | The complete health and calorie app |
| 2 | 02-ai-log | Just say what you ate |
| 3 | 04-fitness | Workouts built for your gear |
| 4 | 06-water | Hydration you can see |
| 5 | 03-search | Every food, every cuisine |
| 6 | 07-mind | Breathe, check in, sleep better |
| 7 | 08-trends | Progress that adapts to you |

Rules followed: the app is shown exactly as it runs, the status bar is clean (9:41, full signal and battery), captions sit above the screen, and there are no device frames (allowed, and nothing to get wrong).

### Why not iPhone Duo screenshots only

App Store Connect requires the 6.9-inch iPhone set; it is what every iPhone shopper sees in search and on the product page. The iPhone Duo sets are extra slots shown to people browsing on an iPhone Duo. So the Duo is the headline in the promotional text, description and nomination, the Duo slots are filled with Duo frames, and the iPhone set stays for everyone else.

## App preview video (optional, 15 to 30 seconds)

1. On iPhone Duo, unfold: Today appears side by side.
2. Say a meal into the Log bar; the items appear with USDA badges.
3. Tap Log, and the ring fills.
4. Add a glass of water and watch the body fill.
5. Fold the phone; the same day is on the outer screen.

Record from the simulator at the slot's resolution. If you trim waiting time, add the on-screen note "Sequences shortened."

## Getting featured

Apple's editors choose apps themselves; nobody can buy or guarantee a feature. What you can do:

1. Submit a **Featuring Nomination** in App Store Connect (Apps, then Featuring, then Nominations) at least two weeks before launch. Lead with what is new:
   • Built for iPhone Duo, with layouts for both screens.
   • A free AI meal logger that runs on device with Apple Intelligence, with no subscription.
   • Workout plans built around the user's real equipment.
   • Deep Apple Health integration, widgets, Live Activities and Siri.
2. Localize the product page, starting with Spanish, Hindi, Portuguese, Japanese and German.
3. Add **In-App Events** (for example a "New Year Fresh Start" challenge).
4. Use **Custom Product Pages**, for example a gym-focused page and an iPhone Duo page.
5. Ask for a review only after a positive moment, such as a 7-day streak, using the system prompt.

## Your website and social posts

• Use Apple's official "Download on the App Store" badge, unchanged, at least 40 px tall onscreen, with clear space around it.
• Say "Dailyhale for iPhone" or "available on the App Store". Never "the Apple App Store" or "iPhone app Dailyhale".
• Write product names exactly: iPhone, iPhone Duo, iPad, App Store, Siri, Apple Health. Never pluralize them or make them possessive.
• Don't use the Apple logo, Apple's icons, or images from apple.com.

Trademark credit line for your website footer or press kit:

> Apple, the Apple logo, iPhone, iPad, Apple Health, Siri and Apple Intelligence are trademarks of Apple Inc., registered in the U.S. and other countries and regions. App Store is a service mark of Apple Inc.

## Seller name

With an individual Apple Developer Program enrollment, "Nikhil Reddy Depa" appears as the developer under the app name and in the Information section. The app itself has one line at the bottom of Profile: "Designed and Developed by Nikhil Reddy Depa".

## App Review Information (paste into "Notes")

Dailyhale is a free food, water, fitness and mindfulness tracker. No account or sign-in is needed. Complete the short setup to reach the main screens.

- Apple Intelligence (Foundation Models, on device): estimates nutrition from a typed or spoken meal (Log a meal bar on Today), reads nutrition labels, and powers the Coach chat. Estimates are matched to USDA FoodData Central values and labeled "USDA" or "estimate". Without Apple Intelligence the app still works with search, barcodes and manual logging.
- Meal photos: analyzed on device when supported. Otherwise the app asks permission before using Apple's Private Cloud Compute.
- HealthKit: optional, in setup or Profile. Reads steps, activity, weight, height, age, sex and sleep. Writes nutrition, water, caffeine, weight, workouts, mindful minutes and State of Mind. No health data is stored in iCloud or shared with third parties.
- Camera: barcodes, labels and meal photos. Microphone and speech recognition: dictating meals.
- Open Food Facts: barcode numbers and packaged-food search terms are sent to openfoodfacts.org.
- Notifications: optional local reminders, set in Profile, under Notifications.
- iPhone Duo: supports both the folded and unfolded screens.
- The privacy policy is in the app under Profile, Privacy Policy.
