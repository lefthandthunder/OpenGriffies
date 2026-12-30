# Photo tools on iOS and Android

Native adaptations of the regular chat gallery and photo selection flow in [ReGrind](https://github.com/codexrunnerregrind/regrind/tree/2f63d60c392720c56a21a0d471237b63ad439ce3). No ReGrind networking or download code is included.

- **Chat photos:** open Photos from a Grindr thread with ordinary photos in the loaded messages. The gallery is scoped to that thread and account. Unsent, expiring, unknown, or missing images don't enter it. It doesn't backfill old messages or offer exports.
- **Shared albums:** find an album by title or sender. Locked and expired albums remain preview-only.
- **Photo editor:** reset crop, rotation, and flips without picking the photo again.
- **Sniffies profile:** select up to six library images in order, then choose **Add to profile**. The existing upload and review flow still applies. A failed batch stops, refreshes the profile if possible, and doesn't replay uploads.

Device checks: open a thread with ordinary and expiring photos, verify only ordinary photos appear, and unsend an ordinary photo while its gallery is open. Try image privacy mode and verify gallery images stay obscured until revealed. Verify a locked album can't open full-size, and that selecting an unlocked album photo opens that specific photo. Try canceling a multi-select, uploading a mixed batch, and changing sessions partway through a batch.
