# IndieWeb Photos on TRMNL

A [TRMNL](https://trmnl.com) plugin that shows a random photo from your own blog on an e-ink display, with the
place, the date of the post and the camera below it. Two portrait photos from the same post sit side by side on a
widescreen display. On an upright display, two landscape photos sit on top of each other.

It works with any blog whose [Micropub](https://micropub.spec.indieweb.org) endpoint answers `q=source` with a
list of posts. So far it has only been tried with blog.notmyhostna.me.

- TRMNL polls the newest 100 photo posts with your token. `src/transform.js` picks from them on TRMNL's servers,
  because TRMNL keeps the old screen when the data stays the same.
- Micropub doesn't say how large a photo is, so the script reads the start of the image files (WebP, JPEG, PNG).
- The place comes from `location` and the date from `published`. The camera comes from `exif.camera` on each photo,
  which isn't part of Micropub. The footer leaves out what is missing.
- The plugin only reads. Give its token as few permissions as your blog allows.

## Development

Needs [trmnlp](https://github.com/usetrmnl/trmnlp), Node, Firefox and ImageMagick.

```sh
trmnlp lint
trmnlp test --report report   # draws every screen with tests/photos.json
MICROPUB_URL=https://example.com/micropub MICROPUB_TOKEN=... trmnlp serve
```

`trmnlp push` rewrites `src/settings.yml` without `polling_headers`. Keep the new `id`, but restore that line
before you push again.
