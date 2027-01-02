"""KMHD's station-hosted daily playlist, restricted to a current track."""

load("encoding/json.star", "json")
load("http.star", "http")
load("humanize.star", "humanize")
load("time.star", "time")

def get_track():
    now = time.now()
    date = now.in_location("America/Los_Angeles").format("2006-01-02")
    query = humanize.url_encode('{"day":"' + date + '"}')
    response = http.get("https://www.kmhd.org/pf/api/v3/content/fetch/playlist?query=" + query, ttl_seconds = 30)
    if response.status_code != 200:
        return None
    entries = json.decode(response.body(), default = None)
    if type(entries) != "list":
        return None
    utc = now.in_location("UTC").format("2006-01-02T15:04:05Z")
    selected = None
    for track in entries:
        if type(track) != "dict":
            continue
        start = track.get("start") or {}
        end = track.get("end") or {}
        if type(start) != "dict" or type(end) != "dict":
            continue
        begin = start.get("utc")
        finish = end.get("utc")
        if type(begin) != "string" or type(finish) != "string" or not begin or not finish or begin > utc or finish <= utc:
            continue
        if selected == None or begin > selected[0]:
            selected = (begin, track)
    if not selected:
        return None
    track = selected[1]
    artists = track.get("artist") or []
    artist = ", ".join([a for a in artists if type(a) == "string" and a]) if type(artists) == "list" else ""
    title = track.get("title") if type(track.get("title")) == "string" else ""
    album = track.get("album") if type(track.get("album")) == "string" else ""
    return (artist, title, album) if artist or title or album else None
