"""MetaRadio stationnow player data, restricted to an unexpired current track."""

load("encoding/json.star", "json")
load("http.star", "http")
load("time.star", "time")

def get_track(url, timezone):
    response = http.get(url, ttl_seconds = 30)
    if response.status_code != 200:
        return None
    return current_track(json.decode(response.body(), default = None), timezone, time.now())

def current_track(data, timezone, now):
    if type(data) != "dict" or type(data.get("now")) != "dict":
        return None
    song = data["now"]
    started = song.get("time")
    duration = song.get("duration")
    if type(started) != "string" or len(started) != 19 or type(duration) not in ["int", "float"] or duration <= 0 or duration > 86400:
        return None
    if started[4] != "-" or started[7] != "-" or started[10] != " " or started[13] != ":" or started[16] != ":":
        return None
    digits = started[0:4] + started[5:7] + started[8:10] + started[11:13] + started[14:16] + started[17:19]
    if not all([c in "0123456789" for c in digits.elems()]):
        return None
    year = int(started[0:4])
    month = int(started[5:7])
    day = int(started[8:10])
    hour = int(started[11:13])
    minute = int(started[14:16])
    second = int(started[17:19])
    if year < 1 or month < 1 or month > 12 or hour > 23 or minute > 59 or second > 59:
        return None
    leap = year % 4 == 0 and (year % 100 != 0 or year % 400 == 0)
    month_days = [31, 29 if leap else 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
    if day < 1 or day > month_days[month - 1] or not time.is_valid_timezone(timezone):
        return None

    # Wall-clock timestamps omit a UTC offset. Reject the ambiguous window
    # after a clock change instead of assigning a repeated hour incorrectly.
    local_now = now.in_location(timezone)
    prior = time.from_timestamp(now.unix - 86400).in_location(timezone)
    if local_now.format("-0700") != prior.format("-0700"):
        return None
    start = time.parse_time(started, format = "2006-01-02 15:04:05", location = timezone)
    age = now.unix - start.unix
    if age < 0 or age >= duration:
        return None
    artist = song.get("artist")
    title = song.get("title")
    album = song.get("album")
    artist = artist.strip() if type(artist) == "string" else ""
    title = title.strip() if type(title) == "string" else ""
    album = album.strip() if type(album) == "string" else ""
    return (artist, title, album) if artist and title else None
