load("encoding/json.star", "json")
load("http.star", "http")

_URL = "https://api-nowplaying.amperwave.net/prt/nowplaying/2/50/%s/nowplaying.json"

def _text(value):
    return value if type(value) == "string" else ""

def get_track(station_id):
    response = http.get(_URL % station_id, ttl_seconds = 30)
    if response.status_code != 200:
        return None
    data = json.decode(response.body(), default = None)
    if type(data) != "dict":
        return None
    performances = data.get("performances") or []
    if type(performances) != "list":
        return None
    for song in performances:
        if type(song) == "dict":
            artist = _text(song.get("artist"))
            title = _text(song.get("title"))
            album = _text(song.get("album"))
            if artist or title or album:
                return (artist, title, album)
    return None
