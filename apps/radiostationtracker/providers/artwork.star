"""Optional portable artwork lookup using the public iTunes Search API."""

load("encoding/json.star", "json")
load("http.star", "http")
load("humanize.star", "humanize")

_SEARCH = "https://itunes.apple.com/search?media=music&entity=song&limit=10&term=%s"

def search_track(track):
    """Return an exact artist/title match and the first artwork candidate."""
    if type(track) not in ["list", "tuple"] or len(track) < 2 or type(track[0]) != "string" or type(track[1]) != "string" or not track[0].strip() or not track[1].strip():
        return (None, None)
    term = humanize.url_encode(track[0].strip() + " " + track[1].strip())
    response = http.get(_SEARCH % term, ttl_seconds = 3600)
    if response.status_code != 200:
        return (None, None)
    return parse_results(response.body(), track[0], track[1])

def parse_results(body, artist_name, track_name):
    """Treat a malformed iTunes response like an empty search result."""
    return select_results(json.decode(body, default = None), artist_name, track_name)

def select_results(data, artist_name, track_name):
    """Pick an exact match for album and the first usable artwork result."""
    if type(data) != "dict" or type(data.get("results")) != "list" or type(artist_name) != "string" or type(track_name) != "string" or not artist_name.strip() or not track_name.strip():
        return (None, None)
    first = None
    match = None
    for result in data["results"]:
        if type(result) != "dict":
            continue
        if first == None and artwork_url(result):
            first = result
        artist, title = result.get("artistName"), result.get("trackName")
        if type(artist) == "string" and type(title) == "string" and artist.strip().lower() == artist_name.strip().lower() and title.strip().lower() == track_name.strip().lower():
            # Prefer the first exact match with an album, but retain an exact
            # match without one if that is all the API provides.
            if match == None or (not album_name(match) and album_name(result)):
                match = result
    return (match, first)

def album_name(match):
    if type(match) != "dict":
        return ""
    album = match.get("collectionName")
    return album.strip() if type(album) == "string" else ""

def artwork_url(result):
    if type(result) != "dict" or type(result.get("artworkUrl100")) != "string":
        return ""
    url = result["artworkUrl100"].strip()
    return url if url.startswith("https://") or url.startswith("http://") else ""

def get_artwork(result, fallback = None):
    url = artwork_url(result)
    if not url:
        url = artwork_url(fallback)
    if not url:
        return None
    image = http.get(url, ttl_seconds = 3600)
    if image.status_code == 200:
        return image.body()
    fallback_url = artwork_url(fallback)
    if fallback_url and fallback_url != url:
        image = http.get(fallback_url, ttl_seconds = 3600)
        if image.status_code == 200:
            return image.body()
    return None
