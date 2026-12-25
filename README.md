# fagbook

fagbook is an unofficial mobile client for Sniffies and Grindr. Sign in to one
network or both. See both on one grid. Read and send chats, places and community
posts from one app. It is not affiliated with Sniffies or Grindr.

## Download

| Platform | File | Version | Needs |
|---|---|---|---|
| iPhone | [`releases/app.ipa`](releases/app.ipa) | 0.2.3 | iOS 17.0 or newer |
| Android | [`releases/app.apk`](releases/app.apk) | 0.2.3 | Android 8.0 or newer |

Install guides:

- [Install on iPhone](docs/install-ios.md)
- [Install on Android](docs/install-android.md)



The IPA file is unsigned, so you must
sign it with an Apple ID and a computer tool such as Sideloadly or AltStore.
The Android app is not on Google Play. Install the APK directly on the phone.

## What the app does

- **Nearby**: Sniffies and Grindr profiles in one grid, nearest first. Filters
  for photo, online, network, age, distance, height, weight, body, position and
  tribes.
- **Profile**: photos, about text, stats and tags, Message and Block.
- **Chats**: both inboxes merged, newest first, with unread badges.
- **Chat**: text and photo messages, seen receipts, send a first message. Send
  photos from the phone library on both networks.
- **Places**: Sniffies places nearby, place pages, who is there, Place Wall and
  directions.
- **Community**: the Sniffies global chat for your area.
- **Accounts**: sign-in and sign-out for each network, live location, choose a
  location on a map, default account location, privacy mode (blur photos), Bark
  message alerts, Away AI replies, a per-chat AI toggle, and Sniffies profile
  editing.
- **Harem**: save profiles locally, UID, photos, and info all persist after block as well as if u login to a new account

Sign-ins are stored on the phone only: in the iPhone Keychain on iOS, and in
the app's private storage on Android. AI keys you add stay on the phone too.

## Source code in this repository

This repository is open source

| Path | What it holds |
|---|---|
| `server.py` | Python server: Sniffies and Grindr sign-in, grid, chats, places, profile editing, AI replies |
| `static/` | Web UI (`index.html`, `join.html`, `welcome.html`, logos, map libraries) |
| `desktop/` | Desktop app wrapper and build scripts for macOS, Windows and Linux |
| `ai-worker/` | Cloudflare Worker for the optional AI auto-responder | originally just cf but current build supports any llm api key
| `infra/` | AWS CloudFormation templates and Lambda handlers (accounts, AI replies, billing, chat) |
| `scripts/` | Helper scripts for member plans |
| `docs/` | Install guides and API notes |
| `releases/` | The latest iPhone and Android builds (`app.ipa`, `app.apk`) |



m