"""All Classical Radio's current composition on KQAC."""

load("encoding/json.star", "json")
load("http.star", "http")
load("time.star", "time")

def _text(value):
    return value if type(value) == "string" else ""

def get_track():
    response = http.get("https://daisy.allclassical.org/json/now_play3.json", ttl_seconds = 30)
    if response.status_code != 200:
        return None
    data = json.decode(response.body(), default = None)
    if type(data) != "dict" or type(data.get("song")) != "dict":
        return None
    song = data["song"]
    end = song.get("end")
    if song.get("displaySong") != True or type(end) not in ["int", "float"] or end <= time.now().unix:
        return None
    title = _text(song.get("title"))
    artists = [_text(song.get("composer")), _text(song.get("ensemble")), _text(song.get("soloist"))]
    artist = " / ".join([name for name in artists if name])
    return (artist, title, "") if artist or title else None
