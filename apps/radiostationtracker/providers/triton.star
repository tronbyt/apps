load("http.star", "http")
load("xpath.star", "xpath")

_URL = "https://np.tritondigital.com/public/nowplaying?mountName=%s&numberToFetch=5&eventType=track"

def get_track(mount):
    """Return the latest reported song; a history entry may have ended."""
    response = http.get(_URL % mount, ttl_seconds = 30)
    if response.status_code != 200:
        return None
    doc = xpath.loads(response.body())
    for entry in doc.query_all_nodes("/nowplaying-info-list/nowplaying-info"):
        artist = entry.query("property[@name='track_artist_name']") or ""
        title = entry.query("property[@name='cue_title']") or ""
        album = entry.query("property[@name='track_album_name']") or ""
        if artist or title or album:
            return (artist, title, album)
    return None
