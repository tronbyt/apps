"""TraxDB's structured now-playing feed, with a 15-minute freshness limit."""

load("encoding/json.star", "json")
load("http.star", "http")
load("time.star", "time")

def get_track(url):
    response = http.get(url, ttl_seconds = 30)
    if response.status_code != 200:
        return None
    data = json.decode(response.body(), default = None)
    if type(data) != "list" or not data or type(data[0]) != "dict":
        return None
    track = data[0]
    stamp = track.get("time")
    if track.get("audio_type") != "Music" or type(stamp) != "string" or len(stamp) != 29:
        return None
    months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    if stamp[3:5] != ", " or stamp[7] != " " or stamp[11] != " " or stamp[16] != " " or stamp[19] != ":" or stamp[22] != ":" or stamp[25:] != " GMT" or stamp[8:11] not in months:
        return None
    digits = stamp[5:7] + stamp[12:16] + stamp[17:19] + stamp[20:22] + stamp[23:25]
    if not all([c in "0123456789" for c in digits.elems()]):
        return None
    month = ["01", "02", "03", "04", "05", "06", "07", "08", "09", "10", "11", "12"][months.index(stamp[8:11])]
    iso = "%s-%s-%sT%sZ" % (stamp[12:16], month, stamp[5:7], stamp[17:25])
    now = time.now()
    latest = now.in_location("UTC").format("2006-01-02T15:04:05Z")
    earliest = (now - time.parse_duration("900s")).in_location("UTC").format("2006-01-02T15:04:05Z")
    if iso > latest or iso < earliest:
        return None
    artist, title, album = track.get("artist"), track.get("title"), track.get("album")
    if type(artist) != "string" or type(title) != "string" or not artist.strip() or not title.strip():
        return None
    return (artist.strip(), title.strip(), album.strip() if type(album) == "string" else "")
