"""WTMD-HD2 AirKast playlist; accept only recent, unambiguous song rows."""

load("encoding/json.star", "json")
load("http.star", "http")
load("time.star", "time")

_URL = "https://api.airkast.net/getPlaylistWebMaster/TlRFNE55MHlNelE9?sig=806ac2268fbeddf8dd0734180ff127fbca434ecc83baf8bbfd33c60a215ba843"

def get_track():
    response = http.get(_URL, ttl_seconds = 30)
    if response.status_code != 200:
        return None
    return current_track(json.decode(response.body(), default = None), time.now())

def _stamp(t, layout):
    return t.in_location("America/New_York").format(layout)

def current_track(data, now):
    if type(data) != "dict" or type(data.get("items")) != "list" or not data["items"] or type(data["items"][0]) != "dict":
        return None
    item = data["items"][0]
    title, artist, stamp = item.get("line1"), item.get("line2"), item.get("line3")
    if item.get("event_name") != "songInfo" or type(title) != "string" or type(artist) != "string" or type(stamp) != "string" or not title.strip() or not artist.strip():
        return None

    # Match the provider's minute-granularity wall time against a bounded
    # sequence of real instants. No parsing of arbitrary dates is needed.
    # Reject a repeated local minute at the autumn DST transition: either
    # occurrence could have been intended by the offset-free provider text.
    layouts = ["3:04pm (et) Mon Jan 2, 2006", "3:04pm (et) Mon Jan 02, 2006"]
    for minute in range(16):
        candidate = now - time.parse_duration(str(minute * 60) + "s")
        for layout in layouts:
            if _stamp(candidate, layout) == stamp:
                before = candidate - time.parse_duration("1h")
                after = candidate + time.parse_duration("1h")
                if _stamp(before, layout) == stamp or _stamp(after, layout) == stamp:
                    return None
                return (artist.strip(), title.strip(), "")
    return None
