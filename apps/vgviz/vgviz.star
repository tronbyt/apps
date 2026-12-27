"""
Applet: VGViz
Summary: Watch classic game replays
Description: Watch SNES and Genesis replays on your display. Pick your games and jump into a random scene, start a level, or play from a bookmark.
Author: scottjg
"""

load("encoding/base64.star", "base64")
load("http.star", "http")
load("random.star", "random")
load("render.star", "canvas", "render")
load("schema.star", "schema")

CDN = "https://replay.computerbullshit.com/"
FPS = 20
FRAME_MS = 1000 // FPS
PAGE_FRAMES = 60 * FPS

# The feed stores a single animated WebP per chapter. Its first 44 bytes
# are a RIFF header, a VP8X canvas and an ANIM chunk. Range reads
# start at independently decodable frames, so only the header needs rebuilding.
OCTET = base64.decode("AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8gISIjJCUmJygpKissLS4vMDEyMzQ1Njc4OTo7PD0+P0BBQkNERUZHSElKS0xNTk9QUVJTVFVWV1hZWltcXV5fYGFiY2RlZmdoaWprbG1ub3BxcnN0dXZ3eHl6e3x9fn+AgYKDhIWGh4iJiouMjY6PkJGSk5SVlpeYmZqbnJ2en6ChoqOkpaanqKmqq6ytrq+wsbKztLW2t7i5uru8vb6/wMHCw8TFxsfIycrLzM3Oz9DR0tPU1dbX2Nna29zd3t/g4eLj5OXm5+jp6uvs7e7v8PHy8/T19vf4+fr7/P3+/w==")
HEADER = base64.decode("UklGRgAAAABXRUJQVlA4WAoAAAASAAAAPwAAHwAAQU5JTQYAAAAAAAD/AAA=")

def byte_size(size):
    return "".join([OCTET[(size // scale) % 256] for scale in [1, 256, 65536, 16777216]])

def get_catalog():
    # Configuration and playback share this small, mutable game index.
    response = http.get(CDN + "v1/catalog.json", ttl_seconds = 600)
    return response.json() if response.status_code == 200 else {}

def manifest_for(info, double):
    variants = info["manifests"]
    if double and "128x64" in variants:
        return variants["128x64"]
    return variants["64x32"]

def pick(keys, previous):
    choices = [key for key in keys if key != previous] or keys
    return choices[int(random.float() * len(choices))]

def choose(games, loaded, previous, route):
    # Draw games uniformly. Only exclude a game if its only choice would repeat.
    last_game = previous.split("-")[0]
    pool = [g for g in games if g != last_game or games[g][route] > 1] or games.keys()
    game = pool[int(random.float() * len(pool))]
    if game not in loaded:
        path = manifest_for(games[game], canvas.is2x())
        response = http.get(CDN + path, ttl_seconds = 86400)
        if response.status_code != 200:
            return "", None
        rows = response.json()
        loaded[game] = {k: c for k, c in rows.items() if route == "chapters" or not c[8]}
    levels = loaded[game]
    if not levels:
        return "", None
    key = pick(levels.keys(), previous)
    return key, levels[key]

def page(clip, start, count):
    # Each row starts with the frame count, path, alpha flag, per-second
    # byte offsets and file size. Index 9 covers starts between seconds.
    frames, path, alpha, offsets, size = clip[:5]
    end = start + count
    if start % FPS == 0:
        first = int(offsets[start // FPS])
    else:
        first = int(clip[9][str(start)])
    limit = (end + FPS - 1) // FPS
    stop = int(size) if limit >= len(offsets) else int(offsets[limit])
    response = http.get(CDN + path, headers = {"Range": "bytes=%d-%d" % (first, stop - 1)}, ttl_seconds = 300)
    if response.status_code != 206:
        return None
    data = response.body()
    if len(data) != stop - first or data[:4] != "ANMF":
        return None

    # The request rounds up to the next second. Walk only the last partial
    # second, skipping each 8-byte chunk header and an optional pad byte.
    if end % FPS and end < frames:
        last = end // FPS
        pos = max(0, int(offsets[last]) - first)
        for _ in range(end - max(start, last * FPS)):
            if data[pos:pos + 4] != "ANMF" or pos + 8 > len(data):
                return None
            length = OCTET.find(data[pos + 4]) + 256 * OCTET.find(data[pos + 5]) + 65536 * OCTET.find(data[pos + 6])
            pos += 8 + length + length % 2
        if pos > len(data):
            return None
        data = data[:pos]

    if count == 1:
        # A single frame can use its VP8L image directly.
        return "RIFF" + byte_size(len(data) - 20) + "WEBP" + data[24:]
    flags = OCTET[18 if alpha else 2]

    # The first frame replaces the whole canvas. Copy its 24-bit dimensions.
    return "RIFF" + byte_size(len(data) + 36) + HEADER[8:20] + flags + HEADER[21:24] + data[14:20] + HEADER[30:] + data

def main(config):
    index = get_catalog()
    if not index:
        return []

    # A game added after the last save inherits the catalog recommendation.
    selected = {}
    for game, info in index.items():
        if config.bool("game_" + game, info.get("recommended", True)):
            selected[game] = info
    if not selected:
        return render.Root(child = render.Text("Pick games"))
    route = "chapters" if config.str("routes", "clean") == "any" else "clean"
    games = {g: info for g, info in selected.items() if info[route] > 0}
    if not games:
        return render.Root(child = render.Text("No match"))

    ms = canvas.max_duration_ms()
    left = (ms + FRAME_MS - 1) // FRAME_MS
    loaded = {}
    key, clip = choose(games, loaded, "", route)
    if not clip:
        return []
    frames = int(clip[0])
    mode = config.str("start", "random")
    start = 0
    if mode == "bookmark":
        start = int(clip[5])
    elif mode == "random":
        # Leave space for the slot when possible, otherwise for five seconds.
        window = left if 0 < left and left < frames else min(5 * FPS, frames)
        start = FPS * int(random.float() * ((frames - window) // FPS + 1))
    if not left:
        left = frames - start

    # A short chapter can finish within a slot. Continue from the next
    # chapter's action entry (index 7), skipping its opening transition.
    pages = []
    for _ in range(100):
        count = min(PAGE_FRAMES, int(clip[0]) - start, left)
        if count <= 0:
            break
        raw = page(clip, start, count)
        if not raw:
            break
        pages.append(render.Root(child = render.Image(src = raw), delay = FRAME_MS, show_full_animation = ms == 0))
        left -= count
        if not left:
            break
        start += count
        if start == clip[0]:
            key, clip = choose(games, loaded, key, route)
            if not clip:
                break
            start = int(clip[7])
    return pages

def dropdown(key, name, options, desc):
    return schema.Dropdown(
        id = key,
        name = name,
        desc = desc,
        icon = "gear",
        default = options[0][0],
        options = [schema.Option(value = k, display = label) for k, label in options],
    )

def playback_fields():
    fields = []
    games = get_catalog()
    for title, game in sorted([(info["title"], key) for key, info in games.items()]):
        recommended = games[game].get("recommended", True)
        fields.append(schema.Toggle(
            id = "game_" + game,
            name = title,
            icon = "gamepad",
            desc = "" if recommended else "Off by default",
            default = recommended,
        ))
    fields.extend([
        dropdown("routes", "Routes", [
            ("clean", "Skip warps and major glitches"),
            ("any", "Include all routes"),
        ], "Minor glitches stay in the rotation."),
        dropdown("start", "Start at", [
            ("random", "Random moment"),
            ("beginning", "Beginning"),
            ("bookmark", "Bookmark"),
        ], "A chapter with no bookmark starts at the beginning."),
    ])
    return fields

def get_schema():
    return schema.Schema(version = "1", fields = playback_fields())
