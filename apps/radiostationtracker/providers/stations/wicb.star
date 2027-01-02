"""WICB's public recent-song history."""

load("encoding/json.star", "json")
load("http.star", "http")
load("time.star", "time")

def _text(value):
    return value.strip() if type(value) == "string" else ""

def get_track():
    response = http.get("https://api-v2.wicb.org/song/history/WICB?limit=1", ttl_seconds = 30)
    if response.status_code != 200:
        return None
    data = json.decode(response.body(), default = None)
    if type(data) != "list" or not data or type(data[0]) != "dict":
        return None
    song = data[0]
    timestamp = song.get("timestamp")
    now = time.now()
    latest = now.in_location("America/New_York").format("2006-01-02 15:04:05")
    earliest = (now - time.parse_duration("15m")).in_location("America/New_York").format("2006-01-02 15:04:05")
    if type(timestamp) != "string" or len(timestamp) != 19 or timestamp < earliest or timestamp > latest:
        return None
    artist = _text(song.get("artist"))
    title = _text(song.get("title"))
    album = _text(song.get("album"))
    return (artist, title, album) if artist and title else None
