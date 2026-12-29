# OpenGriffies for iPhone

A standalone iPhone version of OpenGriffies: sign in to Sniffies, Grindr, or both,
and see both on one grid. It needs no computer or server. The phone talks to
Sniffies and Grindr directly, using the same requests as the original desktop
client.

## What's in it (v0.2.3)

| Screen | What it does |
|---|---|
| **Nearby** | Sniffies and Grindr profiles in one grid, nearest first. Online dot, age, distance, unread count, and a coloured stripe for the network (Sniffies blue, Grindr orange). Filters: has a photo, online now, network, age, distance, height, weight, body, position and tribes (Grindr applies most of them on its side). Pull to refresh. |
| **Profile** | Photos (swipe), about text, stats (height, weight, body, position, tribes, and Sniffies' extended profile), **Message** and **Block**. |
| **Chats** | Both inboxes merged, newest first, with unread badges. Tap a person's photo to open their profile. Refreshes every 20 seconds while open. |
| **Chat** | Text and photo messages, "Seen" receipts, send a reply or a first message. Tap the photo in the title bar to open the profile. **Send photos** from your library on both networks (converted to JPEG, using the system photo picker). Refreshes every 6 seconds and marks messages read. |
| **Places** | Sniffies places nearby in a grid, sorted by **Most popular** or **Closest**. Tap a place to open its page with photos, details, who is there and its Place Wall chat. Every place has a **Directions** button that opens Apple Maps transit directions. |
| **Community** | The Sniffies global chat for your area. Read posts and send your own; when a new post arrives, recent posts from the last two hours stay in the feed. |
| **Accounts** | **Stay active in the background** keeps the app polling, sending Bark alerts and answering with Away AI while it is not on screen (it plays a silent looping audio track so iOS keeps the app alive). Sign in or out of each network. **Live location** moves both profiles to where the phone is; **Choose on map** drops a pin anywhere, with place search; **account location** goes back to the Sniffies account's saved place. **Privacy mode** blurs every photo until you tap the eye. **Message alerts** send new messages to Bark using its `/push` API and a push key (or home-screen URL), with an optional server URL for self-hosted Bark. **Away messages** answers new incoming chats with an AI provider. **Individual AI toggle** shows a per-chat AI switch in each chat's top right corner; that switch answers only that chat, even when Away messages is off, using the same provider, key and prompt. Choose Mistral (default), OpenAI, Anthropic, Google Gemini, Groq, OpenRouter, DeepSeek, Together, or a custom OpenAI-compatible server, or let Auto pick from the key shape. Add your own API key (kept in the Keychain), an optional model, and an optional custom prompt. With no prompt, the AI receives only the chat messages. **Edit profile** (Sniffies): photos (add, remove, make main), About me, and every extended field, each with a show/hide switch. |

The map uses the desktop app's Amazon Location key from `CtrlAltOrion/AWSMap.plist` (git-ignored, copied from `ctrlaltorion/local-config.json`). That key currently only serves tiles to the desktop app's local address, so the phone falls back to Apple's map. To get the AWS map on the phone, allow the app on the key in the AWS console. Place search uses Apple's search, because the key doesn't allow AWS place search. The map pin isn't limited to paid members here, since the phone app has no member accounts.

Sign-ins are saved in the iPhone Keychain, on this device only.

### Not in this version yet

These desktop features are not ported yet: AI Reply drafts, editing your
Grindr profile, more than one Grindr account, CtrlAltOrion member accounts
and paid plans, and grid pages after the first. Sniffies now links up to 7
accounts at the same time.

## Build it

You need **Xcode 16 or newer** (free from the Mac App Store).

1. Open `CtrlAltOrion.xcodeproj`.
2. Pick an iPhone simulator at the top and press **Run** (⌘R).

To put it on your own iPhone:

1. Plug the phone in and pick it at the top of Xcode.
2. Select the **CtrlAltOrion** project → **CtrlAltOrion** target → **Signing & Capabilities**,
   and choose your Apple ID under **Team** (Xcode → Settings → Accounts to add one).
3. Press **Run**. The first time, on the phone, go to **Settings → General → VPN & Device
   Management**, trust your developer profile, and enable **Developer Mode** if asked.

With a free Apple ID the app stops opening after 7 days. Run it from Xcode again to renew it.
A paid Apple Developer account ($99 a year) makes that a year.

From Terminal (simulator build, no signing):

```bash
xcodebuild -project CtrlAltOrion.xcodeproj -scheme CtrlAltOrion -destination 'generic/platform=iOS Simulator' build
```

## Known risks

- **Sniffies and Grindr may refuse the phone.** Both sit behind Cloudflare. The desktop
  app gets through by imitating Firefox's and Android's network fingerprints with the
  `wreq` package. This app uses iOS's normal networking with the same headers and does
  not imitate anything, so some requests may be refused. You'd see "blocked the request"
  or "network check refused" messages. Sniffies is a website people use from iPhone
  Safari, so it is more likely to work than Grindr.
- **The App Store won't accept it.** It can only be installed from Xcode (or a
  sideloading tool) onto your own devices.

## Layout

```
CtrlAltOrion/
  CtrlAltOrionApp.swift     App entry, tab bar, welcome screen
  AppModel.swift         Shared state: accounts, grid, chats, location, away replies
  AwayAI.swift           Away-message AI providers (Mistral, OpenAI, Anthropic and more)
  BackgroundKeeper.swift Silent-audio background keeper for 24/7 polling
  SniffiesClient.swift   Sniffies sign-in, map grid, inbox, chat, profile, block
  GrindrClient.swift     Grindr sign-in, cascade grid, inbox, chat, profile, block
  HTTP.swift             URLSession without shared cookies or redirects
  JSON.swift             Loose JSON reading, date and id checks
  Geohash.swift          12-character geohash
  Keychain.swift         Saved sign-ins
  LocationProvider.swift One-shot GPS fix
  Theme.swift            Desktop colours and small shared views
  Views/                 Grid, Profile, Chats, Chat, Places, Place detail, Community, Accounts
```
