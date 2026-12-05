"""Main K-LOVE player metadata; its now-playing feed has no timestamps."""

load("encoding/json.star", "json")
load("http.star", "http")

def get_track():
    response = http.get("https://www.klove.com/api/music/nowPlaying?channelId=5&streamId=undefined", ttl_seconds = 30)
    if response.status_code != 200:
        return None
    data = json.decode(response.body(), default = None)
    if type(data) != "dict" or type(data.get("nowPlaying")) != "dict":
        return None
    song = data["nowPlaying"]
    artist, title = song.get("artistName"), song.get("songTitle")
    if type(artist) != "string" or type(title) != "string" or not artist.strip() or not title.strip():
        return None

    # Image alt text can be an artist or song, not a reliable album name.
    return (artist.strip(), title.strip(), "")
