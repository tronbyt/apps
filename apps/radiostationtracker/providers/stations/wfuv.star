"""WFUV's station-hosted playlist, accepting only unexpired music entries."""

load("encoding/json.star", "json")
load("http.star", "http")
load("providers/metaradio.star", validate_track = "current_track")
load("providers/radioapi.star", "duration_seconds")
load("time.star", "time")

def get_track():
    response = http.get("https://wfuv.org/sites/default/files/player/playlist/now_playing.json", ttl_seconds = 30)
    if response.status_code != 200:
        return None
    data = json.decode(response.body(), default = None)
    if type(data) != "dict" or type(data.get("live")) != "dict":
        return None
    song = data["live"]
    stamp = song.get("timestamp")
    if song.get("event_type") != "MUSIC" or type(stamp) != "string" or len(stamp) != 15 or stamp[8] != "-":
        return None
    if not all([c in "0123456789" for c in (stamp[:8] + stamp[9:]).elems()]):
        return None
    started = "%s-%s-%s %s:%s:%s" % (stamp[4:8], stamp[0:2], stamp[2:4], stamp[9:11], stamp[11:13], stamp[13:15])
    normalized = {"now": {"time": started, "duration": duration_seconds(song.get("duration")), "artist": song.get("artist"), "title": song.get("title"), "album": song.get("album")}}
    return validate_track(normalized, "America/New_York", time.now())
