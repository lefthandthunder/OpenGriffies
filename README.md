# fagbook

[Tip me on PayPal](https://paypal.me/ctrlaltorionllc) · [Venmo](https://venmo.com/u/Mitchell-Beale-2) · [Donate](#donate)

![fagbook — Sniffies + Grindr. One grid.](images/hero.png)

fagbook is an unofficial mobile client for Sniffies and Grindr. Sign in to one
network or both. See both on one grid. Read and send chats, places and community
posts from one app. It is not affiliated with Sniffies or Grindr.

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

## What is new in 0.4.0

- **One app for both networks**: iPhone and Android now have the same features.
- **Online glow**: an online person's name or header glows soft light green.
  There is no dot or other online marker.
- **Tiny network logos**: a very small Sniffies or Grindr logo marks each
  profile. Turn **Show network logos** off to use plain small text instead.
- **Age filter slider**: pick the youngest and oldest age with a two-thumb
  slider.
- **Grindr recent views**: see who viewed your profile, with locked previews
  that match profiles already loaded on your grid or chats.
- **Profile location card**: open a map of the profile's shared or approximate
  location and get directions.
- **Home screen widgets**: Inbox, Chats, FAG logo and Recap widgets, with four
  themes (Steel, Tactical, Leather, Crimson).
- **Stay active in the background**: keep chats polling for alerts and widgets
  while the app is not on screen.
- **Message alerts**: Bark alerts now have an option to hide message text.
- **Grindr SMS sign-in**: finish a Grindr sign-in with the code Grindr texts.

## What the app does

- **Nearby**: Sniffies and Grindr profiles in one grid, nearest first. Filters
  for photo, online, network, age, distance, height, weight, body, position and
  tribes.
- **Profile**: photos, about text, stats and tags, Message and Block, plus a
  location card with a map and directions.
- **Chats**: both inboxes merged, newest first, with unread badges.
- **Chat**: text and photo messages, seen receipts, send a first message. Send
  photos from the phone library on both networks.
- **Places**: Sniffies places nearby, place pages, who is there, Place Wall and
  directions.
- **Community**: the Sniffies global chat for your area.
- **Recent views**: Grindr profiles that viewed you, with matchable locked
  previews.
- **Accounts**: sign-in and sign-out for each network, live location, choose a
  location on a map, default account location, privacy mode (blur photos),
  widget theme, network logo toggle, background mode, Bark message alerts, Away
  AI replies, a per-chat AI toggle, and Sniffies profile editing.
- **Harem**: save profiles locally. UID, photos and info persist after a block,
  and after you sign in to a new account.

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
