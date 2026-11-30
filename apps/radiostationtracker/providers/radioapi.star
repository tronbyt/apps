"""RadioAPI on-air JSON; only a song with an active interval is current."""

load("encoding/json.star", "json")
load("http.star", "http")
load("time.star", "time")

def duration_seconds(value):
    if type(value) != "string":
        return 0
    parts = value.split(":")
    if len(parts) != 3 or any([len(part) != 2 or any([c not in "0123456789" for c in part.elems()]) for part in parts]):
        return 0
    hours, minutes, seconds = [int(part) for part in parts]
    if minutes > 59 or seconds > 59:
        return 0
    total = hours * 3600 + minutes * 60 + seconds
    return total if total > 0 and total <= 14400 else 0

def get_track(url):
    response = http.get(url, ttl_seconds = 30)
    if response.status_code != 200:
        return None
    data = json.decode(response.body(), default = None)
    if type(data) != "dict" or type(data.get("nowPlaying")) != "list":
        return None
    now = time.now()
    latest = now.in_location("UTC").format("2006-01-02T15:04:05Z")
    selected = None
    for item in data["nowPlaying"]:
        if type(item) != "dict" or item.get("status") != "playing" or item.get("type") != "song":
            continue
        start = item.get("time")
        duration = duration_seconds(item.get("duration"))
        if type(start) != "string" or len(start) != 20 or not duration:
            continue
        earliest = (now - time.parse_duration(str(duration) + "s")).in_location("UTC").format("2006-01-02T15:04:05Z")
        if start <= earliest or start > latest:
            continue
        artist, title, album = item.get("artist"), item.get("title"), item.get("album")
        if type(artist) != "string" or type(title) != "string" or not artist.strip() or not title.strip():
            continue
        if selected == None or start > selected[0]:
            selected = (start, artist.strip(), title.strip(), album.strip() if type(album) == "string" else "")
    return (selected[1], selected[2], selected[3]) if selected else None
