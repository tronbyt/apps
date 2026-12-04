"""RadioKing public current-track widgets with a verified track window."""

load("encoding/json.star", "json")
load("http.star", "http")
load("time.star", "time")

# Selection ID: (widget slug, display name, frequency, market, genre).
RADIOKING_STATIONS = {
    "RADIOKING-COULEURS-JAZZ": ("couleurs-jazz", "Couleurs Jazz Radio", "", "France", "Jazz"),
    "RADIOKING-LE-MELLOTRON": ("lemellotron-stream", "Le Mellotron", "", "Paris, France", "Eclectic"),
    "RADIOKING-LEIPZIG-BEATZ": ("leipzig-beatz", "Leipzig Beatz", "", "Leipzig, Germany", "Dance / Electronic"),
    "RADIOKING-RADIO-DOUDOU": ("radio-doudou", "Radio Doudou", "", "France", "Children's"),
}

def _utc_timestamp(value):
    # The widget returns UTC with a +0000 suffix. Keeping all values in the
    # same fixed-width format makes comparisons chronological.
    if type(value) != "string" or len(value) != 24 or value[19:] != "+0000":
        return ""
    date, hour = value[:10], value[11:19]
    if value[10] != "T" or date[4] != "-" or date[7] != "-" or hour[2] != ":" or hour[5] != ":":
        return ""
    digits = date.replace("-", "") + hour.replace(":", "")
    if len(digits) != 14 or not digits.isdigit():
        return ""
    return value

def track_from_response(data, now):
    if type(data) != "dict" or data.get("forced_title") == True:
        return None
    start = _utc_timestamp(data.get("started_at"))
    end = _utc_timestamp(data.get("end_at"))
    if not start or not end or start > now or end <= now:
        return None
    artist = data.get("artist")
    title = data.get("title")
    if type(artist) != "string" or not artist.strip() or type(title) != "string" or not title.strip():
        return None
    artist, title = artist.strip(), title.strip()
    if artist.lower() == title.lower():
        return None
    album = data.get("album")
    return (artist, title, album.strip() if type(album) == "string" else "")

def get_track(slug):
    response = http.get("https://api.radioking.io/widget/radio/%s/track/current" % slug, ttl_seconds = 30)
    if response.status_code != 200:
        return None
    now = time.now().in_location("UTC").format("2006-01-02T15:04:05-0700")
    return track_from_response(json.decode(response.body(), default = None), now)
