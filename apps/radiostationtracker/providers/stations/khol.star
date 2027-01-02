"""KHOL's station-hosted now-playing JSON, limited to active intervals."""

load("encoding/json.star", "json")
load("http.star", "http")
load("time.star", "time")

def get_track():
    response = http.get("https://891khol.org/wp-json/khol/v1/now-playing", ttl_seconds = 30)
    if response.status_code != 200:
        return None
    data = json.decode(response.body(), default = None)
    if type(data) != "dict" or type(data.get("nowPlaying")) != "dict":
        return None
    track = data["nowPlaying"]
    start, end = track.get("start"), track.get("end")
    now = time.now().in_location("America/Denver").format("2006-01-02T15:04:05-0700")

    # Compare only timestamps with the current local UTC offset. This rejects
    # intervals that straddle a daylight-saving change instead of guessing.
    if type(start) != "string" or type(end) != "string" or len(start) != 24 or len(end) != 24:
        return None
    if start[19:] != now[19:] or end[19:] != now[19:] or not (start <= now and now < end):
        return None
    artist, title, album = track.get("artist"), track.get("song"), track.get("release")
    if type(artist) != "string" or type(title) != "string" or not artist.strip() or not title.strip():
        return None
    return (artist.strip(), title.strip(), album.strip() if type(album) == "string" else "")
