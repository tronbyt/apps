"""Radio France public player songs with an active start/end interval."""

load("encoding/json.star", "json")
load("http.star", "http")
load("time.star", "time")

# Selection ID: (player ID, display name, frequency, market, genre).
RADIO_FRANCE_STATIONS = {
    "FIP": (7, "FIP", "", "France", "Eclectic"),
    "FIP-GROOVE": (66, "FIP Groove", "", "France", "Soul / Funk"),
    "FIP-JAZZ": (65, "FIP Jazz", "", "France", "Jazz"),
    "FIP-METAL": (77, "FIP Metal", "", "France", "Metal"),
    "FIP-MONDE": (69, "FIP Monde", "", "France", "World"),
    "FIP-NOUVEAUTES": (70, "FIP Nouveautes", "", "France", "New Releases / Eclectic"),
    "FIP-REGGAE": (71, "FIP Reggae", "", "France", "Reggae"),
    "FIP-ROCK": (64, "FIP Rock", "", "France", "Rock"),
    "MOUV": (6, "Mouv'", "", "France", "Hip Hop"),
}

def track_from_response(data, now):
    if type(data) != "dict" or type(data.get("steps")) != "dict":
        return None

    best_track = None
    best_start = 0
    for step in data["steps"].values():
        if type(step) != "dict" or step.get("embedType") != "song":
            continue
        start = step.get("start")
        end = step.get("end")
        if type(start) != "int" or type(end) != "int" or start < best_start or start > now or end <= now:
            continue
        artist = step.get("performers")
        if type(artist) != "string" or not artist.strip():
            artist = step.get("authors")
        title = step.get("title")
        if type(artist) != "string" or not artist.strip() or type(title) != "string" or not title.strip():
            continue
        album = step.get("titreAlbum")
        best_track = (artist.strip(), title.strip(), album.strip() if type(album) == "string" else "")
        best_start = start
    return best_track

def get_track(player_id):
    response = http.get("https://api.radiofrance.fr/livemeta/pull/%s" % player_id, ttl_seconds = 30)
    if response.status_code != 200:
        return None
    return track_from_response(json.decode(response.body(), default = None), time.now().unix)
