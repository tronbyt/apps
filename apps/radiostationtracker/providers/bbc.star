"""BBC Sounds music segments, including recently played tracks during gaps."""

load("encoding/json.star", "json")
load("http.star", "http")

# Selection ID: (service ID, display name, frequency, market, genre).
BBC_STATIONS = {
    "BBC-RADIO-1": ("bbc_radio_one", "BBC Radio 1", "", "United Kingdom", "Pop / New Music"),
    "BBC-RADIO-1-ANTHEMS": ("bbc_radio_one_anthems", "BBC Radio 1 Anthems", "", "United Kingdom", "Pop / Dance"),
    "BBC-RADIO-1-DANCE": ("bbc_radio_one_dance", "BBC Radio 1 Dance", "", "United Kingdom", "Dance"),
    "BBC-RADIO-1XTRA": ("bbc_1xtra", "BBC Radio 1Xtra", "", "United Kingdom", "Hip Hop / R&B"),
    "BBC-RADIO-2": ("bbc_radio_two", "BBC Radio 2", "", "United Kingdom", "Adult Contemporary"),
    "BBC-RADIO-3": ("bbc_radio_three", "BBC Radio 3", "", "United Kingdom", "Classical / Jazz"),
    "BBC-RADIO-3-UNWIND": ("bbc_radio_three_unwind", "BBC Radio 3 Unwind", "", "United Kingdom", "Classical / Ambient"),
    "BBC-RADIO-6-MUSIC": ("bbc_6music", "BBC Radio 6 Music", "", "United Kingdom", "Alternative / Indie"),
    "BBC-ASIAN-NETWORK": ("bbc_asian_network", "BBC Asian Network", "", "United Kingdom", "British Asian / South Asian"),
    "BBC-RADIO-SCOTLAND": ("bbc_radio_scotland_fm", "BBC Radio Scotland", "", "Scotland, UK", "Variety"),
}

def _recent_minutes(label):
    if type(label) != "string":
        return None
    words = label.lower().split()
    if words == ["less", "than", "a", "minute", "ago"]:
        return 0
    if len(words) == 3 and words[1] in ["minute", "minutes"] and words[2] == "ago":
        amount = words[0]
        if len(amount) <= 2 and amount.isdigit():
            return int(amount)
    return None

def track_from_response(data):
    if type(data) != "dict" or type(data.get("data")) != "list":
        return None

    # Numeric offsets are relative to the program. Use the API's current flag
    # and recency label, with a short limit on fallback tracks.
    best_track = None
    best_age = 16
    for segment in data["data"]:
        if type(segment) != "dict" or segment.get("segment_type") != "music":
            continue
        titles = segment.get("titles")
        offset = segment.get("offset")
        if type(titles) != "dict" or type(offset) != "dict":
            continue
        artist = titles.get("primary")
        title = titles.get("secondary")
        if type(artist) != "string" or not artist.strip() or type(title) != "string" or not title.strip():
            continue
        track = (artist.strip(), title.strip(), "")
        if offset.get("now_playing") == True:
            return track
        age = _recent_minutes(offset.get("label"))
        if age != None and age < best_age:
            best_track = track
            best_age = age
    return best_track

def get_track(service_id):
    url = "https://rms.api.bbc.co.uk/v2/services/%s/segments/latest?experience=domestic&offset=0&limit=3" % service_id
    response = http.get(url, ttl_seconds = 30)
    if response.status_code != 200:
        return None
    return track_from_response(json.decode(response.body(), default = None))
