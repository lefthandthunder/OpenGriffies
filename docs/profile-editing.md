# How profile editing works

Sniffies details come from the Sniffies web app's own code (sniffies.com, November 2026).
Grindr details come from what this app already calls. No Grindr account was signed in when this was written, so the Grindr calls were not checked live.

## Sniffies

All calls go to the Sniffies API host with the session cookies (`access_token`, `session_id`, …).

**Reading your profile:** `POST /api/authenticate/current` with `{}`.
- `user.data.profile` is the public profile: `blurb`, `images`, `extended`.
- `user.private.profile` is your own copy: `blurb`, `images` (with review `status`), `extended`.
- When the login has expired, Sniffies answers **205** with an empty body and clears the `access_token` cookie.

There is no display name on Sniffies.

### About me (blurb)
`PUT /api/visitor/current/blurb` with `{"blurb": "..."}`.
The response may include `isBlurbSpam: true` and `blurbRedacted`. Text that breaks the NSFW rules is rejected with an error.

### Stats and tags (extended profile)
`POST /api/profile/update` with:

```json
{"publicExtendedProfile": {...}, "privateExtendedProfile": {...}}
```

Always send the whole object for both. Each field is stored twice:
- **private** always holds the value;
- **public** holds the same value, or `null` when that field is hidden ("show on profile" off).

| Key | Kind | Allowed values |
|---|---|---|
| `stats.age` | number | ages |
| `stats.heightInCm` | number | cm |
| `stats.weightInKg` | number | kg |
| `stats.body` | one | slim, athletic, muscular, average, stocky, chubby, large |
| `stats.endowment` | object | `{lengthInCm, isCut}`; unset is `{lengthInCm: null, isCut: null}` |
| `stats.cut` | one | |
| `sexuality.gender` | one | man, woman, nonbinary |
| `sexuality.spectrum` | one | straight, straight-curious, bicurious, bi, gay |
| `sexuality.attitude` | one | side, bottom-sub, bottom, bottom-power, vers-bottom, vers, vers-top, top-sub, top, top-dom |
| `sexuality.expression` | up to 2 | guy types (bear, jock, otter, twink, daddy, …) |
| `scene.attraction` | up to 3 | guy types |
| `scene.hosting` | many | host, travel |
| `scene.public` | many | arcade, bar, bathhouse, beach, car, event, gym, outdoor, park, restroom, sauna, truckstop |
| `scene.action` | up to 3 | ball-play, cuddle, fingering, fucking, jerk-off, oral, rimming, … |
| `scene.interaction` | up to 3 | anonymous, door-open, gloryhole, mutual, vanilla, watch-only, … |
| `scene.fetishes` | up to 6 | grouped: body, clothing, underwear |
| `scene.kinks` | up to 6 | grouped |
| `health.hivStatus` | one | negative, prep, positive, undetectable, unknown, private |
| `health.protection` | one | bareback, bareback-prep, safe, safer-only, safe-or-bareback, lets-talk |
| `health.immunizations` | many | covid-1, monkeypox-1, doxypep, condoms |
| `health.hivTestedDate`, `health.stdTestedDate` | date | |
| `health.drugAbuse`, `health.carrying` | many | |
| `identity.gender`, `identity.ethnicity` | | |

"Unset" is `null` for single choices and `[]` for lists.

### Profile photos
1. `POST /api/upload-signature` with `{"fileName": "<32 chars>-profile-pic.jpeg", "photoGroup": "profile"}`. You get back a presigned S3 `url` and a `key` (`tmp/<you>/<file>`).
2. `PUT` the image bytes to that URL.
3. Do the same for a 120×120 thumbnail named `<same 32 chars>-profile-pic-thumb.jpeg`.
4. `POST /api/v2/visitor/current/set-profile-photo` with `{"fileName": "<main file>", "isPrimaryPhoto": bool, "photoToUnset": null, "isPending": bool}`. To replace a photo, pass the old path as `photoToUnset`.

Other photo calls:
- Remove: `POST /api/v2/visitor/current/unset-profile-photo` with `{"photoToUnset": "<path>"}`.
- Main photo: `POST /api/v2/visitor/set-primary-photo` with `{"photoToSet": "<path>"}`.
- Reorder: `POST /api/v2/visitor/reorder-profile-photos` with `{"images": [...full image objects in the new order]}`.

The responses carry `publicImages` and `privateImages`. New photos are reviewed and classified SFW/NSFW, so they can show as pending first.

### Chat photos (for reference)
Upload with `photoGroup: "chat"` and a name like `<32 chars>-chat-pic.jpeg`, then register it with `POST /api/visitor/current/set-chat-photo` and `{"fileName": ...}`. Without that step the file stays in `tmp/` and recipients see a broken image.

### Other account settings
- `PUT /api/visitor/current/options`: app options.
- `PUT /api/visitor/current/hosting` with `{"hostingType", "setTime", "coordinates"}`.
- `/api/visitor/current/hide` and `/unhide`.
- `/api/visitor/current/travel-mode`.
- `/api/visitor/current/home-location`.

## Grindr

All calls go through `_grindr_authed` in `server.py`.

**Reading your profile:** `GET /v4/me/profile` returns `profiles[0]`.

**Saving text and stats:** `PUT /v3.1/me/profile` with the **full** profile: read the current profile, merge your changes, send it all back. This is the only call that saves `displayName` and `aboutMe`.
- Editable fields: displayName, aboutMe, age, showAge, showDistance, showPosition, showTribes, approximateDistance, showOnMap, nsfw, bodyType, ethnicity, hivStatus, lastTestedDate, relationshipStatus, sexualPosition, height, weight, genders, pronouns, grindrTribes, tribesImInto, lookingFor, meetAt, vaccines, sexualHealth, profileTags, socialNetworks.
- Blocked words come back as `urn:gr:err:hit_banned_terms`.

`PATCH /v4/me/profile` only saves structured fields. It accepts `displayName` and `aboutMe` but ignores them.

### Profile photos
- Upload: `POST /v4/media/upload?thumbCoords=…&takenOnGrindr=true` with the raw image. It returns a `mediaHash`. `thumbCoords` (the crop for the thumbnail) is worked out with Pillow.
- List: `GET /v3.1/me/profile/images?selected=false`. This lists **every** photo you've uploaded, including ones not on your profile.
- Set what's on your profile: `PUT /v3/me/profile/images` with `{"primaryImageHash", "secondaryImageHashes": [...]}`.
- Delete: `DELETE /v3/me/profile/images` with `{"media_hashes": [...]}`.

## Gaps in this app today
- **Sniffies:** About me, photos (add, remove, set main photo) and every stats and tags field in the table above are in the editor, each with a "Show" switch. Photo reordering isn't built yet, and neither are the `identity.*` fields, which the Sniffies site doesn't offer in its own editor. Dates are sent as ISO timestamps; that format hasn't been checked against a live save.
- **Grindr fields:** the editor covers every field in `GRINDR_FIELDS` in `server.py`. Genders, pronouns and tags are loaded from Grindr (`/public/v2/genders`, `/v1/pronouns`, `/v1/tags`). Age isn't editable, because Grindr works it out itself.
- **Grindr photos (fixed 2026-11-22):** an upload is now followed by `PUT /v3/me/profile/images` with your current photos plus the new one. The editor lists only the photos on your profile (from `GET /v7/profiles/<your id>`, falling back to `/v4/me/profile`). Remove takes a photo off your profile without deleting the upload. Uploads send `takenOnGrindr=false`, because marking a photo as taken on Grindr needs the app's signed `/v5/media/upload`, which this client can't make. The thumbnail crop is the largest centred square, sent as `y2,x1,x2,y1`; ReGrind notes that Grindr quietly drops photos with any other crop. Not yet checked against a live Grindr account.
