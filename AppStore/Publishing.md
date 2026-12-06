# Publishing Dailyhale to the App Store

Step by step, from today to "Ready for Distribution". Plan on about a week the first time: enrollment can take a day or two, and review usually takes one to three days.

## 1. Lock in the name (today)

1. Register the web address **dailyhale.app** (about $15 a year at any registrar). It was free when last checked. You'll use it for the privacy policy and support page.
2. Search the exact name at tmsearch.uspto.gov (and India's IP office if you'll launch there).
3. Enroll in the Apple Developer Program as an **Individual** at developer.apple.com/programs ($99 a year). Individual enrollment shows "Nikhil Reddy Depa" as the seller.
4. As soon as enrollment is active, do step 3 below. Creating the app record is what reserves the name "Dailyhale".

## 2. Set up signing in Xcode

1. Open `Dailyhale.xcodeproj`. In Xcode, Settings, Accounts, sign in with your Apple Account.
2. For each target (Dailyhale, DailyhaleWidgetsExtension, DailyhaleTests): Signing & Capabilities, set Team to your name and leave "Automatically manage signing" on.
3. Xcode registers the bundle IDs (`app.dailyhale.ios`, `app.dailyhale.ios.widgets`) and the App Group (`group.app.dailyhale.shared`) for you. Check that the app and widget targets both show **HealthKit** (app only) and **App Groups** with that group ticked.

## 3. Create the app in App Store Connect

appstoreconnect.apple.com, Apps, +, New App:

| Field | Value |
| --- | --- |
| Platforms | iOS |
| Name | Dailyhale: Health & Calories |
| Primary language | English (U.S.) |
| Bundle ID | app.dailyhale.ios |
| SKU | dailyhale-ios-1 |
| User access | Full access |

Then on the app page:

- **Category**: Primary Health & Fitness, secondary Food & Drink.
- **Pricing and Availability**: Free, all countries (or start with the US).
- **App Privacy**: Privacy Policy URL (step 4), then answer the questionnaire **"No, we do not collect data from this app."** Everything stays on device or in Apple Health, and Open Food Facts lookups carry nothing that identifies the user.
- **Age Rating**: answer "None" to everything. Expect 4+.
- **Health & Fitness**: if asked, say the app is a general wellness app, not a medical device.

## 4. Host the privacy policy and support page

The app already shows the full policy inside Profile, Privacy Policy. App Store Connect also needs a public web address.

Easiest free route, GitHub Pages:
1. Create a public repository (for example `dailyhale-site`).
2. Add `index.md` (one paragraph about the app and a support email) and `privacy.md` (copy of `AppStore/PRIVACY.md`, with your support email filled in at the bottom).
3. Repository Settings, Pages, deploy from the main branch.
4. In your registrar, point dailyhale.app at GitHub Pages (Pages settings shows the DNS records), or just use the github.io address.

Use the privacy page as **Privacy Policy URL** and the home page as **Support URL**. Use an email you're happy to make public, ideally a new one such as support@dailyhale.app.

## 5. Product page

Copy everything from `AppStore/Listing.md`: name, subtitle, promotional text, keywords, description, and the App Review notes.

Screenshots: in the version page, Media, upload from `AppStore/Screenshots/final/`:
- **iPhone 6.9" Display**: the 7 files in `iphone-6.9`, in the order listed in Listing.md.
- **iPhone Duo** slots (unfolded and folded): `duo-inner` and `duo-outer`.
- **iPad 13" Display**: `ipad-13`.

Smaller iPhone and iPad sizes are generated from these automatically.

## 6. Build, test on a real phone, upload

1. In Xcode, set the run destination to **Any iOS Device (arm64)**.
2. Product, Archive. The archive is a Release build, so the screenshot demo data is not included.
3. In the Organizer: Distribute App, App Store Connect, Upload. Accept the defaults.
4. After processing (10 to 30 minutes), open TestFlight in App Store Connect, add yourself as an internal tester, and install the build on your iPhone through the TestFlight app.
5. On the real phone, check the things a simulator can't fully test:
   - Apple Intelligence meal logging (type, voice and photo).
   - Apple Health: turn it on, log food and water, confirm they appear in the Health app.
   - Camera barcode scan, and notifications arriving.
   - Widgets, the Control Center control, and the fasting Live Activity.
6. Fix anything you find, bump the **Build** number (1 to 2) in the target's General tab, and archive again.

## 7. Submit for review

1. In the 1.0 version page, choose the build under **Build**.
2. **Export Compliance**: already answered in the app (uses standard encryption only), so there is nothing to fill in.
3. **App Review Information**: no sign-in needed. Paste the notes from Listing.md and add your phone number and email.
4. **Version Release**: choose "Manually release this version" so you control launch day.
5. Add for Review, then Submit to App Review.

If review sends questions, they arrive in App Store Connect under App Review. Answer there; most first-time questions are about Health data use, and the notes already cover it.

## 8. Launch

1. Submit a **Featuring Nomination** (Apps, Featuring, Nominations) at least two weeks before you release. Lead with iPhone Duo support.
2. When approved, press **Release This Version**.
3. Share the link with the official "Download on the App Store" badge (see Listing.md for the rules).

## Submission checklist

| Item | Status |
| --- | --- |
| Name, bundle IDs, App Group renamed to Dailyhale | Done |
| App icon (light, dark, tinted) | Done |
| Screenshots for iPhone 6.9", iPhone Duo (both screens), iPad 13" | Done, in `Screenshots/final` |
| Listing text and App Review notes | Done, in `Listing.md` |
| Privacy policy in the app | Done |
| Privacy manifests (app and widget) and export compliance flag | Done |
| No health data in iCloud (Guideline 5.1.3) | Done |
| Consent before Private Cloud Compute photo upload (5.1.2) | Done |
| Health disclaimer and doctor reminders (1.4.1) | Done |
| AI safety rules for advice (Foundation Models acceptable use) | Done |
| Demo data excluded from Release builds | Done |
| Developer Program enrollment, Team in Xcode | You |
| Register dailyhale.app, host privacy and support pages, support email | You |
| Test on a real Apple Intelligence device through TestFlight | You |
