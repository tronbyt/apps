load("encoding/json.star", "json")
load("http.star", "http")

_URL = "https://api.audacy.com/experience/v2/stations/%s/nowplaying?count=5"

def _text(value):
    return value if type(value) == "string" else ""

def get_track(station_id):
    """Return the latest reported performance, which may not be live."""
    response = http.get(_URL % station_id, ttl_seconds = 30)
    if response.status_code != 200:
        return None
    data = json.decode(response.body(), default = None)
    if type(data) != "dict" or type(data.get("performances")) != "list":
        return None
    for song in data["performances"]:
        if type(song) == "dict":
            artist = _text(song.get("artist"))
            title = _text(song.get("title"))
            album = _text(song.get("album"))
            if artist or title or album:
                return (artist, title, album)
    return None
