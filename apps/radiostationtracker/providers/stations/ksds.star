"""KSDS station player data; lines are documented in its player script."""

load("http.star", "http")

def get_track():
    response = http.get("https://www.jazz88.org/OnTheAir2/", ttl_seconds = 30)
    if response.status_code != 200:
        return None
    fields = response.body().split("\n")
    if len(fields) < 5:
        return None
    artist = fields[2].strip()
    album = fields[3].strip()
    title = fields[4].strip()
    return (artist, title, album) if artist and title else None
