"""KFJC playlist; return the latest recent entry, not necessarily on air."""

load("encoding/json.star", "json")
load("http.star", "http")
load("time.star", "time")

def get_track():
    response = http.get("https://kfjc.org/api/playlists/index.php", ttl_seconds = 30)
    if response.status_code != 200:
        return None
    data = json.decode(response.body(), default = None)
    if type(data) != "dict" or type(data.get("show_info")) != "dict" or type(data.get("playlist")) != "list":
        return None
    now = time.now().unix
    show = data["show_info"]
    if type(show.get("start_time")) not in ["int", "float"] or type(show.get("end_time")) not in ["int", "float"] or not (show["start_time"] <= now and now < show["end_time"]):
        return None
    latest = None
    for entry in data["playlist"]:
        if type(entry) != "dict":
            continue
        played = entry.get("time_played")
        artist, title, album = entry.get("artist"), entry.get("track_title"), entry.get("album_title")
        if type(played) not in ["int", "float"] or played > now or played < now - 1800 or played < show["start_time"]:
            continue
        if type(artist) != "string" or type(title) != "string" or not artist.strip() or not title.strip():
            continue
        if latest == None or played > latest[0]:
            latest = (played, artist.strip(), title.strip(), album.strip() if type(album) == "string" else "")
    return (latest[1], latest[2], latest[3]) if latest else None
