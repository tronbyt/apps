"""Aiir Streaming history; station mapping supplies metadata field order."""

load("encoding/json.star", "json")
load("http.star", "http")
load("time.star", "time")

def get_track(mount, order):
    response = http.get("https://streaming-api.aiir.com/mounts/metadata/history/%s?limit=1" % mount, ttl_seconds = 30)
    if response.status_code != 200:
        return None
    data = json.decode(response.body(), default = None)
    if type(data) != "list" or not data or type(data[0]) != "dict":
        return None
    entry = data[0]
    timestamp, title = entry.get("timestamp"), entry.get("title")
    now = time.now().unix * 1000
    if type(timestamp) not in ["int", "float"] or timestamp > now or timestamp < now - 900000 or type(title) != "string":
        return None

    # Each station chooses its own order. Ambiguous separators and station
    # announcements do not provide enough evidence to split artist/title.
    fields = title.split(" - ")
    if len(fields) != 2 or not fields[0].strip() or not fields[1].strip():
        return None
    if order == "title_artist":
        return (fields[1].strip(), fields[0].strip(), "")
    if order == "artist_title":
        return (fields[0].strip(), fields[1].strip(), "")
    return None
