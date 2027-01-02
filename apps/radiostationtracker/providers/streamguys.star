"""SGmetadata current-track reader for stations publishing player endpoints."""

load("encoding/json.star", "json")
load("http.star", "http")

def get_track(url):
    response = http.get(url, ttl_seconds = 30)
    if response.status_code != 200:
        return None
    data = json.decode(response.body(), default = None)
    if type(data) != "dict":
        return None
    title = data.get("StreamTitle")
    if type(title) != "string" or " - " not in title:
        return None
    parts = title.split(" - ", 1)
    artist = parts[0].strip()
    song = parts[1].strip()
    if not artist or not song:
        return None
    return (artist, song, "")
