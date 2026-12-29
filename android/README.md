# OpenGriffies for Android (v0.2.3)

An Android version of the iPhone app OpenGriffies (the CtrlAltOrion iOS app). Sign in to
Sniffies, Grindr, or both, and see both on one grid.

This is a new app. It is written in Kotlin with Jetpack Compose. It uses the same
Sniffies and Grindr requests as the iOS app and the original desktop client.

## What's in it (v0.2.3)

All the main iOS screens are now on Android:

| Screen | What it does |
|---|---|
| **Welcome** | Sign in to Sniffies and/or Grindr. If Sniffies blocks the phone ("Try again later"), tap **Sign in in browser**. That opens Sniffies in a WebView, you sign in there, and the app takes the cookies. |
| **Nearby** | Sniffies and Grindr profiles in one grid, nearest first. Online dot, age, distance, unread badge, network stripe. Location menu: live location, choose on map, or use the Sniffies account location. Filter button with active count, Harem heart, refresh. "Showing X of Y" with Clear filters. |
| **Filters** | Source (Sniffies/Grindr/both), online only, has photo, age range, distance, height, weight, body type, ethnicity, relationship, looking for, tribes, and more. Saved on the phone. |
| **Chats** | Both inboxes merged, newest first, unread badges. Tap the avatar to open the profile. Refreshes every 20 seconds. |
| **Chat** | Text and photos, "Seen" receipts, photo drawer button (saved chat photos + new photo). Tap a photo to view it full screen. Refreshes every 6 seconds and marks read. Away AI can reply while you are away (if turned on). |
| **Profile** | Full profile from the API: photos, stats, traits, bio, stats rows. Chat, add to Harem, Block. |
| **Places** | Sniffies places list and detail: photos, info, people here, place chat, post to place, Ask AI about the place, Get directions. |
| **Community** | Sniffies community feed, post text or photo from the drawer, trim and save a global photo. |
| **Accounts** | Sign in/out, Edit profile for Sniffies (photos, primary photo, bio, fields, save), location (live / map / account), Privacy mode (blur photos), Bark alerts, Away AI, **Individual AI toggle** (shows a per-chat AI switch in each chat's top right corner; that switch answers only that chat, even when Away messages is off, using the same provider, key and prompt), and **Viewed me** (Grindr). |
| **Harem** | Saved profiles on the phone. Open them, refresh, remove. |
| **Map picker** | Tap the map to set a pin. Place search (OpenStreetMap Nominatim). Uses the same MapLibre map as iOS, with a free OSM fallback if the AWS map key is refused. |
| **Viewed me** | Grindr "Viewed me" list. On a paid account the profiles open. On a free account Grindr only sends locked previews with no profile id, so they cannot be opened. |

Sign-ins are saved in the app's private storage on this phone only, and sent only
to Sniffies and Grindr.

### Photo sending (Sniffies)

The Sniffies photo flow follows the original desktop client exactly:

1. The picked image is re-encoded to JPEG, EXIF rotation is applied, big images are
   scaled down.
2. It is uploaded to S3 (`sniffies-chat-photos.s3.us-west-2.amazonaws.com`) with
   the `-chat-pic.jpeg` name and a 120x120 thumbnail.
3. The app calls `/api/visitor/current/set-chat-photo` with `photoGroup: "chat"`.
4. The chat message sends the short file name.

### Not bypassed

- **Viewed me on a free account:** Grindr's API only sends previews (thumb, name,
  age) with no profile id, so the app cannot open them. The app shows them as
  locked and says so. No paywall or premium check is bypassed.
- **Privacy mode, Bark, Away AI** work the same as on iOS.

## Build it

You need JDK 17, the Android SDK (platform 35, build-tools 35.0.0) and Gradle 8.11.
On this Mac mini they are in `~/android-tools`:

```bash
cd opengriffies-android
export JAVA_HOME=$HOME/android-tools/jdk-17.0.21.1+2/Contents/Home
export ANDROID_HOME=$HOME/android-tools/sdk
~/android-tools/gradle-8.11.1/bin/gradle assembleRelease
```

The signed APK is written to `app/build/outputs/apk/release/app-release.apk`.
A copy is in `dist/opengriffies-0.2.3.apk`.

The launcher icon comes from `icon/opengriffies-icon-source.png` (sent by email, subject
"Apk app icon"). It was resized into `app/src/main/res/mipmap-*/ic_launcher.png`
(48, 72, 96, 144 and 192 px).

The release key is at `~/android-tools/opengriffies-release.jks` (alias `OpenGriffies`).
The passwords are `opengriffies-release` unless you set `OPENGRIFFIES_KEYSTORE_PASSWORD` and
`OPENGRIFFIES_KEY_PASSWORD`. Keep this key: updates must be signed with the same key.

## Install it

1. Copy `dist/opengriffies-0.2.3.apk` to the Android phone.
2. Open it, and allow "Install unknown apps" for the app you opened it from.
3. It needs Android 8.0 or newer.

## Known risks

- **Sniffies and Grindr may refuse the phone.** Both sit behind Cloudflare. The iOS
  app does not imitate a browser fingerprint, and neither does this app. Sniffies
  blocks can be worked around with **Sign in in browser** on the Welcome screen.
- **Google Play will likely reject it.** Install it by sideloading only.

## Layout

```
app/src/main/java/website/ctrlaltorion/opengriffies/
  MainActivity.kt       App entry, tabs, back stack, notice dialog
  Screens.kt            Welcome, Nearby, Chats, Chat, shared rows and bubbles
  AccountsScreen.kt     Accounts tab: sign-in, location, privacy, Bark, Away
  FiltersScreen.kt      Filters
  ProfileScreen.kt      Profile
  PlacesScreen.kt       Places list and place detail
  CommunityScreen.kt    Community feed
  ViewsScreen.kt        Grindr Viewed me
  HaremScreen.kt        Harem and saved profile
  EditProfileScreen.kt  Sniffies edit profile
  MapPickerScreen.kt    Map picker (MapLibre WebView + Nominatim search)
  PhotoViewer.kt        Full-screen viewer and photo drawer
  AppModel.kt           Shared state: accounts, grid, chats, filters, settings
  SniffiesClient.kt     Sniffies API: auth, grid, inbox, chat, photos, places, community, profile
  GrindrClient.kt       Grindr API: auth, cascade, inbox, chat, photos, views
  AwayAI.kt             Away AI providers and prompts
  ImagePrep.kt          JPEG re-encode, EXIF rotation, resize, thumbnail
  SniffiesFields.kt     Sniffies profile fields
  Net.kt                HTTP, loose JSON reading, dates, ids, geohash
  Models.kt             Card, Conversation, Message, Place, filters, traits
  Theme.kt              Colours, PrivacyState, RemoteImage (blur + eye)
  LocationProvider.kt   One-shot GPS fix
  HelloWebView.kt       (browser sign-in helpers in AppModel/Screens)
app/src/main/assets/map/
  index.html            MapLibre page with Android JS bridge
  maplibre-gl.js/.css   Same MapLibre build as iOS
```
