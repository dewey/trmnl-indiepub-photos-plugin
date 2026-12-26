# IndieWeb Photos on TRMNL

A [TRMNL](https://trmnl.com) plugin that shows a random photo from your own blog on an e-ink display, with the
place, the date of the post and the camera below it. Two portrait photos from the same post sit side by side on a
widescreen display. On an upright display, two landscape photos sit on top of each other.

It works with any blog whose [Micropub](https://micropub.spec.indieweb.org) endpoint answers `q=source` with a
list of posts. Tried with blog.notmyhostna.me and with WordPress 7.2.

- TRMNL polls the newest 100 photo posts with your token. `src/transform.js` picks from them on TRMNL's servers,
  because TRMNL keeps the old screen when the data stays the same.
- Micropub doesn't say how large a photo is, so the script reads the start of the image files (WebP, JPEG, PNG).
- The place comes from `location` and the date from `published`. The camera comes from `exif.camera` on each photo,
  which isn't part of Micropub. The footer leaves out what is missing.
- The plugin only reads. Give its token as few permissions as your blog allows.

## WordPress

Tested with WordPress 7.2.0, Micropub 2.5.5 and IndieAuth 5.1.0.

1. Install and activate the [IndieAuth](https://wordpress.org/plugins/indieauth/) and
   [Micropub](https://wordpress.org/plugins/micropub/) plugins.
2. Open Users → Manage Tokens. Under Add Token, enter a name and tick only `read`. With nothing ticked, the
   token can create and update posts.
3. Set the expiry time to 0. The default is 3600 seconds, after which the plugin stops working.
4. Click Add New Token and copy the token. It is only shown once.
5. In the plugin's settings on TRMNL, enter the token and the endpoint,
   `https://example.com/wp-json/micropub/1.0/endpoint` with your own address.

WordPress only lists photos that were posted with a Micropub app. It leaves out images added in the block editor and
doesn't send camera names. Its `read` token doesn't list drafts, but it can open one if you know its address.

## Development

Needs [trmnlp](https://github.com/usetrmnl/trmnlp), Node, Firefox and ImageMagick.

```sh
trmnlp lint
trmnlp test --report report   # draws every screen with tests/photos.json
MICROPUB_URL=https://example.com/micropub MICROPUB_TOKEN=... trmnlp serve
```

`trmnlp push` rewrites `src/settings.yml` without `polling_headers`. Keep the new `id`, but restore that line
before you push again.
