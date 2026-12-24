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

The iPhone app is not on the App Store. The IPA file is unsigned, so you must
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
- **Harem**: saved profiles on the phone.

Sign-ins are stored on the phone only: in the iPhone Keychain on iOS, and in
the app's private storage on Android. AI keys you add stay on the phone too.

## Source code in this repository

This repository holds the full source of the desktop and web app (chillboyz),
which shares the same Sniffies and Grindr requests as the phone apps:

| Path | What it holds |
|---|---|
| `server.py` | Python server: Sniffies and Grindr sign-in, grid, chats, places, profile editing, AI replies |
| `static/` | Web UI (`index.html`, `join.html`, `welcome.html`, logos, map libraries) |
| `desktop/` | Desktop app wrapper and build scripts for macOS, Windows and Linux |
| `ai-worker/` | Cloudflare Worker for the optional AI auto-responder |
| `infra/` | AWS CloudFormation templates and Lambda handlers (accounts, AI replies, billing, chat) |
| `scripts/` | Helper scripts for member plans |
| `docs/` | Install guides and API notes |
| `releases/` | The latest iPhone and Android builds (`app.ipa`, `app.apk`) |

### Run the server from source

You need Python 3.11 or newer. Grindr sign-in also needs the `wreq` package.

```bash
python3 server.py
```

Then open <http://127.0.0.1:8765>. The server listens on `127.0.0.1` only.
Accounts, settings and AI keys stay in `~/.config/sniffies-messages/` on your
computer. Saved sign-ins are encrypted with a key in your system keychain.

For a native window, install `pywebview` and run `python3 desktop/app.py`.
To build desktop installers, see [`desktop/README.md`](desktop/README.md).

### Configure the optional services

- **AI auto-responder Worker**: see [`ai-worker/README.md`](ai-worker/README.md).
  Set your own Cloudflare account ID in `ai-worker/wrangler.toml` and your own
  `AUTH_TOKEN` secret.
- **Member accounts and billing**: deploy `infra/auth-api.yaml` and
  `infra/accounts.yaml` in your own AWS account. Set your own values for the
  parameters (for example `OwnerEmail` and `SessionSecret`).

## How it works

- The AI Reply menu can write replies with Amazon Bedrock, an OpenAI-compatible
  API, or the Cloudflare Worker. It starts in **Drafts** mode. Auto-send is
  opt-in.
- Sniffies photo uploads go to S3 and then call the Sniffies chat photo API.
- Profile editing follows the Sniffies and Grindr calls listed in
  [`docs/profile-editing.md`](docs/profile-editing.md).

## Risks

- Sniffies and Grindr may block requests from a phone. Sniffies sign-in can use
  the in-app browser as a workaround.
- The Grindr connection identifies as Grindr's Android app. This goes against
  Grindr's terms, and Grindr can ban accounts for it.
- Automated replies may break site rules. Use them at your own risk.

## License and credit

fagbook is an unofficial client. It is not affiliated with Sniffies or Grindr.
