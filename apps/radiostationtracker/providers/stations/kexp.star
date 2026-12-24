"""KEXP's public playlist: display the most recent entry when it is a track."""

load("encoding/json.star", "json")
load("http.star", "http")

def _text(value):
    return value if type(value) == "string" else ""

def get_track():
    response = http.get("https://api.kexp.org/v2/plays/?limit=1", ttl_seconds = 30)
    if response.status_code != 200:
        return None
    data = json.decode(response.body(), default = None)
    if type(data) != "dict" or type(data.get("results")) != "list" or not data["results"]:
        return None
    play = data["results"][0]
    if type(play) != "dict" or play.get("play_type") != "trackplay":
        return None
    artist = _text(play.get("artist"))
    title = _text(play.get("song"))
    album = _text(play.get("album"))
    return (artist, title, album) if artist or title or album else None
