# Install OpenGriffies on iPhone

This page explains how to install the iPhone app from `releases/app.ipa`.

- Version: 0.4.0 (build 12)
- Needs: iOS 17.0 or newer
- Size: about 3.7 MB
- Bundle ID: `website.ctrlaltorion.opengriffies`

## Read this first

Installing the app on iPhone is hard and finicky. Read all of this before you start.

- **You need LocalDevVPN.** As far as I know, the IPA will not install without LocalDevVPN. A recent fix may exist that changes this, but it is not confirmed. Do not count on installing without LocalDevVPN.
- **You must have downloaded the app from the App Store before.** The app was on the App Store earlier. Your Apple ID must have downloaded it there before. If your Apple ID never downloaded the app from the App Store, the IPA will not install.
- **The app is not on the App Store now.** You cannot download it from the App Store today.

## How I installed it (ILoader)

I used ILoader and its **Import IPA** option.

1. Download `releases/app.ipa` from this repository to the iPhone. You can open the link in Safari.
2. Install LocalDevVPN on the iPhone and turn it on. Keep it on during the install.
3. Install ILoader on the iPhone and open it. Sign in with the Apple ID that downloaded the app from the App Store before.
4. Tap **Import IPA** in ILoader and pick the `app.ipa` file.
5. Select the app, then tap install and follow the prompt on the screen.
6. After the install finishes, open the OpenGriffies app. If iOS asks you to trust the developer, open **Settings → General → VPN & Device Management**, tap your Apple ID and tap **Trust**.

## If it does not work

- Check that LocalDevVPN is on.
- Check that you signed in with the Apple ID that downloaded the app from the App Store before.
- A free Apple ID signs the app for 7 days. The app stops opening when the signing expires. Import the IPA again to renew it.
- If Sniffies blocks the sign-in, use the browser sign-in option on the welcome screen.

## Use the app on the phone only

Sign-ins are stored in the iPhone Keychain on this device only. AI keys you add
in **Away messages** stay in the Keychain too.
