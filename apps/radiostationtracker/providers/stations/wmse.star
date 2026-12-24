"""WMSE current-show playlist, using the most recent fresh DJ entry."""

load("encoding/json.star", "json")
load("http.star", "http")
load("time.star", "time")

def get_track():
    response = http.get("https://wmse.fly.dev/api/shows/current-show", ttl_seconds = 30)
    if response.status_code != 200:
        return None
    data = json.decode(response.body(), default = None)
    if type(data) != "dict" or type(data.get("songs")) != "list":
        return None
    now = time.now()
    latest = now.in_location("America/Chicago").format("2006-01-02 15:04:05")
    earliest = (now - time.parse_duration("15m")).in_location("America/Chicago").format("2006-01-02 15:04:05")
    selected = None
    for song in data["songs"]:
        if type(song) != "dict":
            continue
        date, clock = song.get("date"), song.get("time")
        if type(date) != "string" or len(date) != 10 or type(clock) != "string" or len(clock) != 8:
            continue
        stamp = date + " " + clock
        if stamp < earliest or stamp > latest:
            continue
        artist, title, album = song.get("artist_name"), song.get("song_name"), song.get("disk_name")
        if type(artist) != "string" or type(title) != "string" or not artist.strip() or not title.strip():
            continue
        if selected == None or stamp > selected[0]:
            selected = (stamp, artist.strip(), title.strip(), album.strip() if type(album) == "string" else "")
    return (selected[1], selected[2], selected[3]) if selected else None
