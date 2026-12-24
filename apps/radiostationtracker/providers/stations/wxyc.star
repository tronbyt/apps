"""WXYC's public DJ flowsheet: the latest recently logged track."""

load("encoding/json.star", "json")
load("http.star", "http")
load("time.star", "time")

def get_track():
    response = http.get("https://api.wxyc.org/flowsheet/latest", ttl_seconds = 30)

    # A 204 is an empty flowsheet, and is not JSON.
    if response.status_code != 200:
        return None
    return current_track(json.decode(response.body(), default = None), time.now())

def current_track(entry, now):
    if type(entry) != "dict" or entry.get("entry_type") != "track":
        return None
    stamp = entry.get("add_time")
    artist, title, album = entry.get("artist_name"), entry.get("track_title"), entry.get("album_title")
    if type(stamp) != "string" or len(stamp) != 24 or stamp[4] != "-" or stamp[7] != "-" or stamp[10] != "T" or stamp[13] != ":" or stamp[16] != ":" or stamp[19] != "." or stamp[23] != "Z":
        return None
    digits = stamp[0:4] + stamp[5:7] + stamp[8:10] + stamp[11:13] + stamp[14:16] + stamp[17:19] + stamp[20:23]
    if not all([c in "0123456789" for c in digits.elems()]):
        return None
    latest = now.in_location("UTC").format("2006-01-02T15:04:05.000Z")
    earliest = (now - time.parse_duration("900s")).in_location("UTC").format("2006-01-02T15:04:05.000Z")
    if stamp > latest or stamp < earliest:
        return None
    if type(artist) != "string" or type(title) != "string" or not artist.strip() or not title.strip():
        return None

    # add_time records when a DJ logged the track, not when it started or
    # ended. Recent entries can still differ from what is on air.
    return (artist.strip(), title.strip(), album.strip() if type(album) == "string" else "")
