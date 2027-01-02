"""Hubbard Listen Live song cues, restricted to the cue's active interval."""

load("encoding/json.star", "json")
load("http.star", "http")
load("time.star", "time")

def positive_int(value):
    if type(value) == "int":
        return value if value > 0 else None
    if type(value) != "string" or not value or len(value) > 15 or not all([c in "0123456789" for c in value.elems()]):
        return None
    number = int(value)
    return number if number > 0 else None

def current_track(result, now):
    if type(result) != "dict" or not result.get("success") or type(result.get("data")) != "dict":
        return None
    cues = result["data"].get("response")
    if type(cues) != "list" or not cues or type(cues[0]) != "dict":
        return None
    cue = cues[0]
    if cue.get("type") != "song" or type(cue.get("data")) != "dict":
        return None
    start = positive_int(cue.get("timestamp"))
    duration = positive_int(cue.get("time"))
    if start == None or duration == None or duration > 86400000 or now < start or (now - start) * 1000 >= duration:
        return None
    song = cue["data"]
    artist = song.get("artist")
    title = song.get("description")
    album = song.get("album")
    artist = artist.strip() if type(artist) == "string" else ""
    title = title.strip() if type(title) == "string" else ""
    album = album.strip() if type(album) == "string" else ""
    metadata = song.get("metadata")
    group = metadata.get("release_group") if type(metadata) == "dict" else None
    if not album and type(group) == "dict" and group.get("primary-type") == "Album" and type(group.get("title")) == "string":
        album = group["title"].strip()
    return (artist, title, album) if artist and title else None

def get_track(url):
    response = http.post(url, headers = {"Content-Type": "application/json"}, json_body = {"limit": "1"})
    if response.status_code != 200:
        return None
    return current_track(json.decode(response.body(), default = None), time.now().unix)
