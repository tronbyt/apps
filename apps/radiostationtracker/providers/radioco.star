"""Radio.co public status; retain its unclassified metadata as one display line."""

load("encoding/json.star", "json")
load("http.star", "http")
load("time.star", "time")

def get_track(station_id):
    response = http.get("https://public.radio.co/stations/%s/status" % station_id, ttl_seconds = 30)
    if response.status_code != 200:
        return None
    return current_track(json.decode(response.body(), default = None), time.now())

def current_track(data, now):
    if type(data) != "dict" or data.get("status") != "online" or type(data.get("current_track")) != "dict":
        return None
    track = data["current_track"]
    stamp = track.get("start_time")
    raw = track.get("title")
    if type(raw) != "string" or not raw.strip() or type(stamp) != "string":
        return None

    # Accept only Radio.co's sampled UTC form; unknown formats and offsets
    # are rejected. An age bound is not a guarantee that the item is on air.
    if len(stamp) != 25 or stamp[4] != "-" or stamp[7] != "-" or stamp[10] != "T" or stamp[13] != ":" or stamp[16] != ":" or stamp[19:] != "+00:00":
        return None
    digits = stamp[0:4] + stamp[5:7] + stamp[8:10] + stamp[11:13] + stamp[14:16] + stamp[17:19]
    if not all([c in "0123456789" for c in digits.elems()]):
        return None
    iso = stamp[0:19] + "Z"
    latest = now.in_location("UTC").format("2006-01-02T15:04:05Z")
    earliest = (now - time.parse_duration("900s")).in_location("UTC").format("2006-01-02T15:04:05Z")
    if iso > latest or iso < earliest:
        return None

    # No song type or trustworthy field boundaries are supplied. In
    # particular, a third hyphen-separated field is not necessarily an album.
    # Leave artist empty to avoid speculative iTunes lookups or album art.
    return ("", raw.strip(), "")
