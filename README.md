# fagbook

**this is an open source project, if you're hesitant to install because you are worried about malicious code, and youre not fluent in Kotlin/Flutter: Sign up for Freebuff, its a free coding agent** (bonus points if you use my referral link https://freebuff.com/?ref=ref-4cb1fdf8-7c7d-4227-8b35-01abd591e7d5&via=rewards_link so I can get a free macbook pro) **and run the following prompts** 

**Security Review**
Audit all [ios/Android app files] in Github repo mitchellorion/fagbook plus all related repo files look for malicious or risky code: Look for malicious or risky code: unknown servers or hardcoded domains, secrets or keys, obsfucated blobs, runtime code download, hidden permissions, contact/location/clipboard/mic/camera access, trackers or analytics, disabled TLS/ATS checks, Javascript bridges in WebViews, shell commands, and suspicious dependencies. For each finding give file:line, what it does, severity, and a code quote. Report only what you verify.

**Rebuild it locally** 
go to terminal/powershell and run the following commands 
windows:
winget install npm nodejs 
npm install -g freebuff
freebuff 

As custom with apple youll have to do an extra step: Install the package manager Homebrew (google this im too lazy)

brew install npm nodejs
npm install -g freebuff
freebuff

THEN:

Clone the repo, check for malicious code malicious or risky code: Look for malicious or risky code: unknown servers or hardcoded domains, secrets or keys, obsfucated blobs, runtime code download, hidden permissions, contact/location/clipboard/mic/camera access, trackers or analytics, disabled TLS/ATS checks, Javascript bridges in WebViews, shell commands, and suspicious dependencies remove them and then build it for [Android/Ios --choose one--] install all required dependencies and walk me through install instructions

[Tip me on PayPal](https://paypal.me/ctrlaltorionllc) · [Venmo](https://venmo.com/u/Mitchell-Beale-2) · [Donate](#donate)

![fagbook — Sniffies + Grindr. One grid.](images/hero.png)

fagbook is an unofficial mobile client for Sniffies and Grindr that unlocks and ads a handful of both previously pay-walled features as well as a few new ones. We are not affiliated with Sniffies or Grindr.

Features included - **no membership required**:


**Grindr**
- Unlimited Profiles
- Full Viewed Me unlocked
- Read receipts
- More Filtering Options
- IOS widgets for random stats, as well as recent chats
- Location Spoofing

**Sniffies**
- Read receipts
- More Filtering Options
- The ability to create an anon account to swap to at anytime
- See who blocked you **this feature is reliant on the previous, as it has to pull UIDs and then find the accounts which it cant do on your account since you are blocked**
- Save profiles locally that persist even if the user deletes or blocks
- Location Spoofing


## Download

| Platform | File | Version | Needs |
|---|---|---|---|
| iPhone | [`releases/app.ipa`](releases/app.ipa) | 0.4.0 | iOS 17.0 or newer |
| Android | [`releases/app.apk`](releases/app.apk) | 0.4.0 | Android 8.0 or newer |

Platform pages:

- [fagbook on iPhone](docs/ios.md)
- [fagbook on Android](docs/android.md)

Install guides:

- [Install on iPhone](docs/install-ios.md)
- [Install on Android](docs/install-android.md)

The iPhone app is not on the App Store. The IPA file is unsigned, so you must
sign it with an Apple ID and a computer tool such as Sideloadly or AltStore.
The Android app is not on Google Play. Install the APK directly on the phone.
 
Sign-ins are stored on the phone only: in the iPhone Keychain on iOS, and in
the app's private storage on Android. AI keys you add stay on the phone too.

## Screenshots

| Nearby | Profile | Chats |
|:---:|:---:|:---:|
| <img src="images/preview-grid.png" width="230"> | <img src="images/preview-profile.png" width="230"> | <img src="images/preview-chats.png" width="230"> |

| Recent views | Filters | Home screen widgets |
|:---:|:---:|:---:|
| <img src="images/preview-views.png" width="230"> | <img src="images/preview-filters.png" width="230"> | <img src="images/preview-widgets.png" width="300"> |

These mockups use stylized male torso silhouettes in place of real photos.

## Platform pages

Both apps have the same feature set. Pick a platform page for the details:

- **[iPhone](docs/ios.md)** — IPA, signing, widgets, background mode and iOS
  specifics.
- **[Android](docs/android.md)** — APK, version code, widgets, background
  notification and Android specifics.

## Source code in this repository

This repository is open source. It holds the full source code for both mobile
apps, written in Swift for iPhone and Kotlin for Android.

| Path | What it holds |
|---|---|
| `ios/` | iPhone app source in Swift: Xcode project (`Chillboyz.xcodeproj`), app code, widgets (`ChillboyzWidgets/`), assets and config |
| `android/` | Android app source in Kotlin: Gradle project, app code (`app/src/main/java/website/chillboyzclub/fagbook/`), resources, widgets and manifest |
| `ai-worker/` | Cloudflare Worker for the optional AI auto-responder. It started as a Cloudflare Worker, but the current build supports any LLM API key. |
| `infra/` | AWS CloudFormation templates and Lambda handlers (accounts, AI replies, billing, chat) |
| `scripts/` | Helper scripts for member plans |
| `docs/` | Platform pages, install guides and API notes |
| `releases/` | The latest iPhone and Android builds (`app.ipa`, `app.apk`) |
| `images/` | App preview images used on this page |

## Build from source

- **iPhone:** open `ios/Chillboyz.xcodeproj` in Xcode. The `Chillboyz` scheme
  builds the app and its widgets.
- **Android:** open `android/` in Android Studio, or run
  `gradle assembleStandardRelease` in `android/` with JDK 17 and the Android
  SDK. The **fdroid** flavor builds a separate app named **F*G** (package
  `website.chillboyzclub.fagbook.fdroid`): run `gradle assembleFdroidRelease`.
  It installs next to the normal app and has its own F-Droid metadata in
  `fastlane/`.

## Risks

This project is based on OpenGrind, an open source Grindr client. So there is no
risk of a ban, or at least none have been reported as far as I know. I have been
tinkering with the Sniffies API for a while now and have never been banned for
it, so you should be good. Still, I take no responsibility for any possible
account ban. I can only speak from my own experience.

## Donate

fagbook is free. If it helps you, a tip covers build and hosting costs.

[![Donate with PayPal](https://img.shields.io/badge/PayPal-ctrlaltorionllc-00457C?style=for-the-badge&logo=paypal&logoColor=white)](https://paypal.me/ctrlaltorionllc)
[![Donate with Venmo](https://img.shields.io/badge/Venmo-Mitchell--Beale--2-008CFF?style=for-the-badge&logo=venmo&logoColor=white)](https://venmo.com/u/Mitchell-Beale-2)
[![Donate with Solana](https://img.shields.io/badge/Solana-AP2DvRB...cdpxhUx-9945FF?style=for-the-badge&logo=solana&logoColor=white)](https://solscan.io/account/AP2DvRBCtT39LpvWCxD6XYpqwoB7B5CXBtefScdpxhUx)
[![Donate with Ethereum](https://img.shields.io/badge/Ethereum-0x62a9...9128-3C3C3D?style=for-the-badge&logo=ethereum&logoColor=white)](https://etherscan.io/address/0x62a9d3981f34077e96a20abd60e42ff77d599128)

Crypto addresses (tap to copy in your wallet app):

- **Solana (SOL):** `AP2DvRBCtT39LpvWCxD6XYpqwoB7B5CXBtefScdpxhUx`
- **Ethereum (ETH):** `0x62a9d3981f34077e96a20abd60e42ff77d599128`

F-Droid: use the **Donate** link on the app page, or the links above.

## License and credit

fagbook is free software under the GNU General Public License v3.0. See
[`LICENSE`](LICENSE).

fagbook is an unofficial client. It is not affiliated with Sniffies or Grindr.
