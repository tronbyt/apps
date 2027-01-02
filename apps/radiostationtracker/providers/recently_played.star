"""Shared station-hosted recently-played endpoint (KHUM and KSLG)."""

load("encoding/json.star", "json")
load("http.star", "http")
load("time.star", "time")

def get_track(url, timezone = "America/Los_Angeles"):
    response = http.get(url, ttl_seconds = 30)
    if response.status_code != 200:
        return None
    data = json.decode(response.body(), default = None)
    if type(data) != "dict" or not data.get("success"):
        return None
    encoded = data.get("currentSong")
    if type(encoded) != "string" or not encoded:
        return None
    song = json.decode(encoded, default = None)
    if type(song) != "dict":
        return None
    timestamp = song.get("time")
    now = time.now()
    latest = now.in_location(timezone).format("2006-01-02 15:04:05")
    earliest = (now - time.parse_duration("15m")).in_location(timezone).format("2006-01-02 15:04:05")
    if type(timestamp) != "string" or len(timestamp) != 19 or timestamp < earliest or timestamp > latest:
        return None
    artist = song.get("artist")
    title = song.get("title")
    if type(artist) != "string" or type(title) != "string" or not artist.strip() or not title.strip():
        return None
    return (artist.strip(), title.strip(), "")
