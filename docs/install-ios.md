# Install fagbook on iPhone

This page explains how to install the iPhone app from `releases/app.ipa`.

- Version: 0.4.0 (build 12)
- Needs: iOS 17.0 or newer
- Size: about 3.7 MB
- Bundle ID: `website.chillboyzclub.chillboyz`

## Read this first

fagbook is not on the App Store. The IPA file is **unsigned**. iOS will not
open it directly from Safari, Files, AirDrop or Mail. You must sign it with an
Apple ID and install it with a computer. A free Apple ID works, but the app
stops opening after 7 days. To renew it, install it again.

## What you need

- An iPhone with iOS 17.0 or newer and a cable.
- A Mac (macOS 11 or newer) or a Windows PC (Windows 10 or newer).
- A free Apple ID.

## Option A: Sideloadly (Mac or Windows)

1. Download the file `releases/app.ipa` from this repository to your computer.
2. Install Sideloadly from <https://sideloadly.io>.
3. Connect the iPhone to the computer and trust the computer on the phone.
   On Windows, install the Apple Devices app from the Microsoft Store first.
4. Open Sideloadly. Pick your iPhone.
5. Drag `app.ipa` into the IPA box.
6. Enter your Apple ID.
7. Click **Start**. Sideloadly signs the app and sends it to the phone. Enter
   the password or code when it asks.
8. On the iPhone, open **Settings → General → VPN & Device Management**. Tap
   your Apple ID and tap **Trust**.
9. Open the fagbook app.

## Option B: AltStore (Mac or Windows)

1. Install AltServer on your computer from <https://altstore.io>.
2. Connect the iPhone and install AltStore on it.
3. On the computer, use **AltServer → Sideload .ipa**. Pick `releases/app.ipa`.
4. Enter your Apple ID when it asks.
5. Open the app from AltStore.

## If the app does not open

- Make sure you trusted the developer profile in **Settings → General → VPN & Device Management**.
- The app needs iOS 17.0 or newer. Check **Settings → General → About → iOS Version**.
- A free Apple ID signs the app for 7 days. Install it again to renew it.
- If Sniffies blocks the sign-in, use the browser sign-in option on the welcome screen.

## Use the app on the phone only

Sign-ins are stored in the iPhone Keychain on this device only. AI keys you add
in **Away messages** stay in the Keychain too.
