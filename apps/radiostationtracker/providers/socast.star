"""SoCast public station player JSONP, with no extra service or credentials."""

load("encoding/json.star", "json")
load("http.star", "http")
load("time.star", "time")

def get_track(url):
    response = http.get(url, ttl_seconds = 30)
    if response.status_code != 200:
        return None
    body = response.body().strip()
    prefix = "jsonpcallback("
    if not body.startswith(prefix) or not body.endswith(");"):
        return None
    data = json.decode(body[len(prefix):-2], default = None)
    if type(data) != "dict":
        return None
    start = data.get("last_played")
    now = time.now().unix
    if type(start) not in ["int", "float"] or start <= 0 or start > now or now - start > 86400:
        return None
    artist = data.get("artist_name")
    title = data.get("song_name")
    artist = artist if type(artist) == "string" else ""
    title = title if type(title) == "string" else ""
    return (artist, title, "") if artist or title else None
