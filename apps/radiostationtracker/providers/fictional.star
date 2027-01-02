"""Fictional stations cycle a local catalog; no real broadcasts are queried."""

load("encoding/json.star", "json")
load("providers/fictional_data.json", catalog_file = "file")
load("time.star", "time")

_CATALOG = json.decode(catalog_file.readall())
FICTIONAL_TRACKS = _CATALOG["tracks"]
FICTIONAL_TOTAL_MS = _CATALOG["totals"]

FICTIONAL_STATIONS = {
    "KBHR-TV": {"frequency": "570 AM", "market": "Cicely, AK", "genre": "Fictional", "show": "Northern Exposure"},
    "WKRP-TV": {"frequency": "1530 AM", "market": "Cincinnati, OH", "genre": "Fictional", "show": "WKRP in Cincinnati"},
    "KBilly-TV": {"frequency": "", "market": "Fictional station", "genre": "Fictional", "show": "Reservoir Dogs"},
    "RadioRock-TV": {"frequency": "203 meters", "market": "Fictional station", "genre": "Fictional", "show": "The Boat That Rocked"},
    "HardHarry-TV": {"frequency": "92 FM", "market": "Fictional station", "genre": "Fictional", "show": "Pump Up the Volume"},
    "WELOVE-TV": {"frequency": "108 FM", "market": "Brooklyn, NY", "genre": "Fictional", "show": "Do the Right Thing"},
}

def get_track(station):
    tracks = FICTIONAL_TRACKS.get(station, [])
    if not tracks:
        return None

    # The generated sum includes a 3.5-minute fallback for unknown durations.
    position = (time.now().unix * 1000) % FICTIONAL_TOTAL_MS[station]
    for track in tracks:
        duration = track[3] if type(track[3]) == "int" and track[3] > 0 else 210000
        if position < duration:
            return (track[0], track[1], track[2])
        position -= duration
    return None
