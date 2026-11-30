load("encoding/json.star", "json")
load("http.star", "http")
load("time.star", "time")

_URL = "https://api.iheart.com/api/v3/live-meta/stream/%s/trackHistory"

def _text(value):
    return value if type(value) == "string" else ""

def latest_track(data, now):
    """Return the newest valid reported play, including its timestamps, or None."""
    if type(data) != "dict" or type(data.get("data")) != "list":
        return None
    latest = None
    for play in data["data"]:
        if type(play) != "dict":
            continue
        start = play.get("startTime")
        if type(start) not in ["int", "float"] or start <= 0 or start > now:
            continue
        artist = _text(play.get("artist"))
        title = _text(play.get("title"))
        album = _text(play.get("album"))
        if not artist and not title and not album:
            continue
        if latest == None or start > latest["start"]:
            latest = {"artist": artist, "title": title, "album": album, "start": start, "end": play.get("endTime")}
    return latest

def get_track(station_id):
    """Fetch last reported play. A past end time does not imply current airplay."""
    response = http.get(_URL % station_id, ttl_seconds = 30)
    if response.status_code != 200:
        return None
    return latest_track(json.decode(response.body(), default = None), time.now().unix)
