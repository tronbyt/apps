"""KNLT 95.5 The Pass: station-published StreamGuys metadata history."""

load("encoding/json.star", "json")
load("http.star", "http")
load("time.star", "time")

# Both identifiers are published in the station's public player configuration:
# https://makeascene.media/knlt/ . They identify this station's scraper.
_URL = "https://jetapi.streamguys.com/bdee67b0b543d0686e4c480896cb35d2ff535df7/scraper/4196d9cf-af48-4a52-92dc-a64c72a77009/metadata/all"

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

    # Samples follow title - artist. Multiple delimiters, missing fields,
    # and stale values cannot be reliably interpreted. Metadata has no
    # duration or item type, so a fresh announcement can still appear.
    fields = raw.split(" - ")
    if len(fields) != 2 or not fields[0].strip() or not fields[1].strip():
        return None
    return (fields[1].strip(), fields[0].strip(), "")
