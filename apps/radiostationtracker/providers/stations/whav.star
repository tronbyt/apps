"""WHAV-LP: station-published StreamGuys metadata history."""

load("encoding/json.star", "json")
load("http.star", "http")
load("time.star", "time")

# Published by the station's player configuration:
# https://player.streamguys.com/whav/sgplayer3/config.json
_URL = "https://jetapi.streamguys.com/ec0083bc59b1306e0f2b893f097128509d8b8c29/scraper/64d87e03-15ca-4b51-a59c-7d7fd8d4911f/metadata/all"

def get_track():
    response = http.get(_URL, ttl_seconds = 30)
    if response.status_code != 200:
        return None
    return current_track(json.decode(response.body(), default = None), time.now().unix)

def current_track(data, now_unix):
    if type(data) != "list" or not data or type(data[0]) != "dict":
        return None
    entry = data[0]
    stamp, raw = entry.get("timestamp"), entry.get("StreamTitle")
    if type(stamp) not in ["int", "float"] or stamp > now_unix * 1000 or stamp < (now_unix - 900) * 1000 or type(raw) != "string":
        return None

    # Samples use artist - title. Reject ambiguous delimiters and empty fields;
    # a timestamp is an update time, not a song end or type guarantee.
    fields = raw.split(" - ")
    if len(fields) != 2 or not fields[0].strip() or not fields[1].strip():
        return None
    return (fields[0].strip(), fields[1].strip(), "")
