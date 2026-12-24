load("encoding/json.star", "json")
load("http.star", "http")
load("time.star", "time")

KUTX_URL = "https://cadence.nprstations.org/api/cadence/widget/b90e054f-2565-42b1-aff5-c744bc8fc70d?format=json"

def text_field(value):
    return value if type(value) == "string" else ""

def kutx_song(song, now):
    if type(song) != "dict" or type(song.get("duration")) not in ["int", "float"] or song.get("duration") <= 0:
        return None
    start = song.get("start") or {}
    if type(start) != "dict" or type(start.get("utc")) != "string" or not start.get("utc") or start.get("utc") > now:
        return None
    artists = song.get("artist") or []
    if type(artists) != "list":
        artists = []
    artists = [a for a in artists if type(a) == "string" and a]
    if any([a.startswith("on KUTX") for a in artists]):
        return None
    artist = ", ".join(artists)
    title = text_field(song.get("title"))
    album = text_field(song.get("album"))
    if not artist and not title and not album:
        return None
    return (start.get("utc"), artist, title, album)

def kutx_playlist(data, now):
    latest = None
    for episode in data.get("episodes", []):
        if type(episode) != "dict" or type(episode.get("episode")) != "dict":
            continue
        for song in episode["episode"].get("songs", []):
            candidate = kutx_song(song, now)
            if candidate and (latest == None or candidate[0] > latest[0]):
                latest = candidate
    return latest

def get_track():
    response = http.get(KUTX_URL, ttl_seconds = 30)
    if response.status_code != 200:
        return None
    data = json.decode(response.body(), default = None)
    if type(data) != "dict":
        return None
    now = time.now()
    now_utc = now.in_location("UTC").format("2006-01-02T15:04:05Z")
    song = kutx_song(data.get("currentlyPlayingSong"), now_utc)
    if song == None:
        date = now.in_location("America/Chicago").format("2006-01-02")
        playlist = http.get(KUTX_URL.replace("?format=json", "/day?date=" + date + "&format=json"), ttl_seconds = 30)
        if playlist.status_code == 200:
            day = json.decode(playlist.body(), default = None)
            if type(day) == "dict" and type(day.get("episodes")) == "list":
                song = kutx_playlist(day, now_utc)
    return (song[1], song[2], song[3]) if song else None
