"""WPGU's current track embedded in its server-rendered page."""

load("encoding/json.star", "json")
load("http.star", "http")
load("time.star", "time")

def _text(value):
    return value.strip() if type(value) == "string" else ""

def _song_from_page(body):
    # Next.js can divide a single record across several script tags. Decode
    # and join the payloads before looking for the play-history record.
    fragments = body.split("<script>self.__next_f.push(")
    payloads = []
    for fragment in fragments[1:]:
        end = fragment.find(")</script>")
        if end < 0:
            return None
        raw = fragment[:end]
        if not raw.startswith("[1,"):
            continue
        chunk = json.decode(raw, default = None)
        if type(chunk) == "list" and len(chunk) > 1 and type(chunk[1]) == "string":
            payloads.append(chunk[1])
    for line in "".join(payloads).split("\n"):
        if '"playHistory":{"song":' not in line:
            continue
        colon = line.find(":")
        if colon < 0:
            return None
        record = json.decode(line[colon + 1:], default = None)
        if type(record) != "list" or len(record) < 4 or type(record[3]) != "dict":
            return None
        data = record[3].get("initialData")
        if type(data) != "dict" or type(data.get("playHistory")) != "dict":
            return None
        songs = data["playHistory"].get("song")
        return songs[0] if type(songs) == "list" and songs else None
    return None

def get_track():
    response = http.get("https://wpgu.com/", ttl_seconds = 30)
    if response.status_code != 200:
        return None
    song = _song_from_page(response.body())
    if type(song) != "dict":
        return None
    stamp = song.get("programStartTS")
    duration = song.get("duration")
    if type(stamp) != "string" or len(stamp) != 20 or type(duration) != "string" or not duration:
        return None
    for char in duration.elems():
        if char not in "0123456789":
            return None
    length = int(duration)
    if length <= 0 or length > 86400:
        return None
    start = time.parse_time(stamp, format = "02 Jan 2006 15:04:05", location = "UTC")
    now = time.now().unix
    if start.unix > now or now >= start.unix + length:
        return None
    artist = _text(song.get("artist"))
    title = _text(song.get("title"))
    album = _text(song.get("album"))
    return (artist, title, album) if artist and title else None
