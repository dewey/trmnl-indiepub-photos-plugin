// Picks a random photo from a Micropub post list (q=source), and a second one of the same shape
// from the same post for screens with room for two. TRMNL only redraws when the data changes,
// so the picking happens here and not in the markup.
const HEADER_BYTES = 256 * 1024;
const MAX_CANDIDATES = 8;

async function run(input) {
  if (!Array.isArray(input.items)) return {}; // refused or unreachable, see "message" in shared.liquid

  const all = input.items.filter(isPublic).flatMap(photosOf);
  const last = input.trmnl?.previous_merge_variables?.photos?.[0]?.url;
  const [first] = shuffle(all.length > 1 ? all.filter((photo) => photo.url !== last) : all);
  if (!first) return { photos: [] };

  const others = shuffle(all.filter((photo) => photo.post === first.post && photo.url !== first.url)).slice(0, MAX_CANDIDATES);
  const [shape, ...shapes] = await Promise.all([first, ...others].map((photo) => shapeOf(photo.url)));
  const second = shape && others.find((_, i) => shapes[i] === shape);

  return {
    shape: shape || "landscape",
    location: first.location,
    date: first.date,
    photos: [first, second].filter(Boolean).map(({ url, alt, camera }) => ({ url, alt, camera })),
  };
}

// Not every server honours post-status, and a token can see drafts and scheduled posts.
function isPublic({ properties = {} }) {
  const status = properties["post-status"]?.[0];
  return (!status || status === "published") && !(new Date(properties.published?.[0]) > new Date());
}

// A photo is a URL, or { value, alt } with camera details under "exif" where the server sends them.
function photosOf({ properties = {} }, post) {
  const location = placeName([properties.location].flat()[0]); // WordPress sends it without the list
  const date = dayOf(properties.published?.[0]);
  return [properties.photo || []].flat()
    .map((photo) => (typeof photo === "string" ? { value: photo } : photo))
    .filter((photo) => photo?.value)
    .map(({ value, alt, exif }) => ({ url: value, alt: alt || "", camera: exif?.camera || null, location, date, post }));
}

// "Berlin, Germany" from an h-adr, the name of an h-card, or plain text. Coordinates and links say nothing.
function placeName(location) {
  if (!location) return null;
  if (typeof location === "string") return /^(geo|https?):/i.test(location) ? null : location;
  const { name, locality, region, "country-name": country } = location.properties || {};
  const parts = [(name || locality || region)?.[0], country?.[0]].filter((part) => typeof part === "string" && part);
  return [...new Set(parts)].join(", ") || null;
}

// "26 Apr 2026", the day as the blog wrote it, whatever the time zone.
function dayOf(published) {
  const day = new Date(String(published).slice(0, 10));
  return isNaN(day) ? null : day.toLocaleDateString("en-GB", { day: "numeric", month: "short", year: "numeric", timeZone: "UTC" });
}

function shuffle(list) {
  return list.map((item) => [Math.random(), item]).sort((a, b) => a[0] - b[0]).map(([, item]) => item);
}

// Micropub doesn't say how large a photo is, but the start of the file does. Without an answer the photo is shown alone.
async function shapeOf(url) {
  try {
    const response = await fetch(url, { headers: { range: `bytes=0-${HEADER_BYTES - 1}` }, signal: AbortSignal.timeout(2500) });
    if (!response.ok) return null;
    let bytes = Buffer.alloc(0);
    for await (const chunk of response.body) { // leaving the loop cancels the rest of the download
      bytes = Buffer.concat([bytes, chunk]);
      const size = imageSize(bytes);
      if (size) return size[0] < size[1] ? "portrait" : "landscape";
      if (bytes.length >= HEADER_BYTES) break;
    }
  } catch {}
  return null;
}

// [width, height] of a WebP, PNG or JPEG, or null until enough of the file is there.
function imageSize(bytes) {
  if (bytes.length < 30) return null;
  if (bytes.toString("latin1", 8, 12) === "WEBP") {
    const format = bytes.toString("latin1", 12, 16);
    if (format === "VP8X") return [bytes.readUIntLE(24, 3) + 1, bytes.readUIntLE(27, 3) + 1];
    if (format === "VP8L") return [(bytes.readUInt32LE(21) & 0x3fff) + 1, ((bytes.readUInt32LE(21) >>> 14) & 0x3fff) + 1];
    return [bytes.readUInt16LE(26) & 0x3fff, bytes.readUInt16LE(28) & 0x3fff];
  }
  if (bytes.readUInt32BE(0) === 0x89504e47) return [bytes.readUInt32BE(16), bytes.readUInt32BE(20)];
  if (bytes.readUInt16BE(0) === 0xffd8) return jpegSize(bytes);
  return null;
}

function jpegSize(bytes) {
  let sideways = false;
  for (let at = 2; at + 9 <= bytes.length; at += 2 + bytes.readUInt16BE(at + 2)) {
    const marker = bytes[at + 1];
    if (marker >= 0xc0 && marker <= 0xcf && ![0xc4, 0xc8, 0xcc].includes(marker)) {
      const size = [bytes.readUInt16BE(at + 7), bytes.readUInt16BE(at + 5)];
      return sideways ? size.reverse() : size;
    }
    const end = at + 2 + bytes.readUInt16BE(at + 2);
    if (end > bytes.length) return null;
    if (marker === 0xe1 && bytes.toString("latin1", at + 4, at + 8) === "Exif") {
      sideways = exifOrientation(bytes.subarray(at + 10, end)) >= 5;
    }
  }
  return null;
}

// Phones store upright photos sideways, with an orientation of 5 to 8.
function exifOrientation(tiff) {
  const little = tiff.toString("latin1", 0, 2) === "II";
  const short = (at) => (little ? tiff.readUInt16LE(at) : tiff.readUInt16BE(at));
  const start = little ? tiff.readUInt32LE(4) : tiff.readUInt32BE(4);
  for (let i = 0; i < short(start); i++) {
    const entry = start + 2 + i * 12;
    if (short(entry) === 0x0112) return short(entry + 8);
  }
  return 1;
}
