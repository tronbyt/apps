"""New York Public Radio's public currently-playing endpoint."""

load("encoding/json.star", "json")
load("http.star", "http")
load("time.star", "time")

def _name(value):
    if type(value) != "dict":
        return ""
    name = value.get("name")
    return name if type(name) == "string" else ""

def get_track(slug):
    response = http.get("https://api.wnyc.org/api/v1/whats_on/" + slug + "/", ttl_seconds = 30)
    if response.status_code != 200:
        return None
    data = json.decode(response.body(), default = None)
    if type(data) != "dict":
        return None
    play = data.get("current_playlist_item")
    if type(play) != "dict":
        return None
    entry = play.get("catalog_entry")
    if type(entry) != "dict":
        return None
    start = play.get("start_time_ts")
    duration = entry.get("length")
    now = time.now().unix
    if type(start) not in ["int", "float"] or type(duration) not in ["int", "float"] or duration <= 0 or start > now or now >= start + duration:
        return None
    title = entry.get("title")
    title = title if type(title) == "string" else ""
    artists = [_name(entry.get("composer")), _name(entry.get("ensemble"))]
    artist = " / ".join([name for name in artists if name])
    return (artist, title, "") if artist or title else None
