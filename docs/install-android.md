# Install OpenGriffies on Android

This page explains how to install the Android app from `releases/app.apk`.

- Version: 0.4.0 (version code 6)
- Needs: Android 8.0 or newer
- Size: about 7.6 MB
- Package name: `website.ctrlaltorion.opengriffies`

## Read this first

OpenGriffies is not on Google Play. You install it yourself from the APK file
("sideloading"). The APK is signed with the app's release key. Future updates
must use the same key.

## On the phone

1. Open `releases/app.apk` on the phone, or download it to the phone and open it
   from **Files** or **Downloads**.
2. Android asks for permission to install apps from this source. Tap
   **Settings** and turn on **Allow from this source** for the app you used to
   open the file (for example Chrome or Files).
3. Tap **Install**.
4. If Google Play Protect shows a warning, tap **More details → Install anyway**.
5. Open the OpenGriffies app.

## With a computer (adb)

1. Download `releases/app.apk` to your computer.
2. On the phone, open **Settings → About phone** and tap **Build number** seven
   times to turn on developer options.
3. Open **Settings → System → Developer options** and turn on **USB debugging**.
4. Connect the phone and run:

```bash
adb install releases/app.apk
```

## If the app does not install

- Check the Android version in **Settings → About phone**. It must be 8.0 or newer.
- If an older test build of the app is installed with another signing key,
  uninstall it first.
- If Sniffies blocks the sign-in, tap **Sign in in browser** on the welcome
  screen.

## Use the app on the phone only

Sign-ins stay in the app's private storage on the phone only. AI keys you add
in **Away messages** stay on the phone too.
