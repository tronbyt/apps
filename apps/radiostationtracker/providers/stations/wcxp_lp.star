"""CHIRP Radio's public playlist; ignore missing or stale track records."""

load("encoding/json.star", "json")
load("http.star", "http")
load("time.star", "time")

def get_track():
    response = http.get("https://storage.googleapis.com/chirpradio-public/playlist.json", ttl_seconds = 30)
    if response.status_code != 200:
        return None
    data = json.decode(response.body(), default = None)
    if type(data) != "dict" or type(data.get("now_playing")) != "dict":
        return None
    song = data["now_playing"]
    played = song.get("played_at_gmt_ts")
    now = time.now().unix
    if type(played) not in ["int", "float"] or played <= 0 or played > now or now - played > 1800:
        return None
    artist = song.get("artist")
    title = song.get("track")
    album = song.get("release")
    artist = artist.strip() if type(artist) == "string" else ""
    title = title.strip() if type(title) == "string" else ""
    album = album.strip() if type(album) == "string" else ""
    return (artist, title, album) if artist and title else None
