"""
Applet: Tour de France
Summary: Tour de France race tracker
Description: Live gaps, stage profiles, results, GC and jersey leaders for the Tour de France, with a countdown in the off-season.
Author: Harv3yUpdyk3
"""

load("cache.star", "cache")
load("encoding/json.star", "json")
load("http.star", "http")
load("render.star", "canvas", "render")
load("schema.star", "schema")
load("time.star", "time")

# Undocumented JSON feed behind the official live site, racecenter.letour.fr.
# Feeds that don't exist (yet) return HTTP 200 with an empty body.
API = "https://racecenter.letour.fr/api/"
ELEVATION_API = "https://api.open-meteo.com/v1/elevation"

RACE_TZ = "Europe/Paris"
FONT = "tom-thumb"
WIDTH = 64
HEIGHT = 32

YELLOW = "#ffd500"
GREEN = "#00b140"
RED = "#ff2020"
WHITE = "#ffffff"
GREY = "#888888"
BLACK = "#000000"

TTL_LIVE = 60
TTL_DAY = 3600
TTL_LONG = 43200

# Stage type code: (label, stand-in silhouette in metres, evenly spaced)
STAGE_TYPES = {
    "PLN": ("Flat", [100, 130, 100, 150, 110, 130, 100]),
    "VAL": ("Hilly", [100, 300, 180, 420, 220, 450, 250, 400]),
    "HMG": ("Mountains", [200, 500, 1300, 500, 1600, 600, 1900]),
    "PAS": ("ITT", [100, 160, 200, 150, 120]),
    "EQU": ("TTT", [100, 160, 200, 150, 120]),
}

# Stage type code: (bar height, colour, dimmed colour) in the route chart.
ROUTE_BARS = {
    "PLN": (3, "#30e060", "#106028"),
    "VAL": (6, "#ffd500", "#705c00"),
    "HMG": (11, "#ff4030", "#801810"),
    "PAS": (4, "#40a0ff", "#164a80"),
    "EQU": (4, "#40a0ff", "#164a80"),
}

# Published elevation gain of each stage in metres, as the feed doesn't have it.
# Adding up the climbs between route checkpoints comes out far too low.
ELEVATION_GAIN = {
    "2027": [2000, 3000, 3000, 2200, 1900, 1500, 200, 3100, 3750, 3750, 4750, 1600, 1500, 4300, 2500, 200, 2000, 5400, 4300, 1700, 800],
}

# Classification code: jersey colour. These are the "general" standings.
JERSEYS = [
    ("itg", "yellow"),
    ("ipg", "green"),
    ("img", "polka"),
    ("ijg", "white"),
]

# The feed names places in French.
PLACES = {
    "Édimbourg": "Edinburgh",
    "Barcelone": "Barcelona",
    "Tarragone": "Tarragona",
    "Paris Champs-Élysées": "Paris",
}

ACCENTS = {
    "À": "A",
    "Á": "A",
    "Â": "A",
    "Ä": "A",
    "Å": "A",
    "Ã": "A",
    "Æ": "AE",
    "Ç": "C",
    "Č": "C",
    "Ć": "C",
    "È": "E",
    "É": "E",
    "Ê": "E",
    "Ë": "E",
    "Ě": "E",
    "Î": "I",
    "Ï": "I",
    "Í": "I",
    "Ł": "L",
    "Ñ": "N",
    "Ń": "N",
    "Ô": "O",
    "Ö": "O",
    "Ó": "O",
    "Ø": "O",
    "Œ": "OE",
    "Ř": "R",
    "Š": "S",
    "Ś": "S",
    "Ù": "U",
    "Û": "U",
    "Ü": "U",
    "Ú": "U",
    "Ý": "Y",
    "Ž": "Z",
    "Ż": "Z",
}

# ---------------------------------------------------------------- data

def fetch(name, ttl):
    """Returns a decoded feed, or [] if it is missing or malformed."""
    resp = http.get(API + name, ttl_seconds = ttl)
    if resp.status_code != 200 or resp.body().strip() == "":
        return []
    data = json.decode(resp.body(), [])
    return data if type(data) == "list" else []

def fetch_stages(year):
    stages = [s for s in fetch("stage-%d" % year, TTL_DAY) if s.get("stage") and s.get("date")]
    return sorted(stages, key = lambda s: s["stage"])

def ref_id(ref):
    return (ref or "").split(":")[-1]

def fetch_people(year):
    """Returns ({rider id: rider}, {bib: rider})."""
    teams = {t["_id"]: t for t in fetch("team-%d" % year, TTL_LONG)}
    by_id = {}
    by_bib = {}
    for r in fetch("allCompetitors-%d" % year, TTL_LONG):
        if "bib" not in r:
            continue
        rider = {
            "name": rider_name(r),
            "team": teams.get(ref_id(r.get("$team")), {}).get("code", ""),
            "team_name": plain(teams.get(ref_id(r.get("$team")), {}).get("name", "?")).removeprefix("Team ").replace("Uae Team", "UAE").replace("Ef ", "EF ").replace(" |", ""),
        }
        by_id[r["_id"]] = rider
        by_bib[int(r["bib"])] = rider
    return by_id, by_bib

def fetch_rankings(year, stage, ttl):
    """Returns {classification: ranking entries}, using the furthest checkpoint of each."""
    best = {}
    for r in fetch("rankingType-%d-%d" % (year, stage), ttl):
        kind = r.get("type")
        if not kind:
            continue

        # Riders who abandoned are listed with negative positions.
        entries = [e for e in r.get("rankings", []) if e.get("position", 0) > 0]
        length = r.get("length", 0)
        if entries and (kind not in best or length > best[kind][0]):
            best[kind] = (length, sorted(entries, key = lambda e: e["position"]))
    return {k: v[1] for k, v in best.items()}

def latest_results(year, stages, now):
    """Returns (stage, rankings) for the most recent stage with final standings."""
    today = now.format("2006-01-02")
    done = []
    for s in stages:
        day = s["date"][:10]
        if day < today:
            done.append(s)
        elif day == today:
            end = stage_time(s, "endTime")

            # A stage can finish ahead of schedule, but not by more than an hour.
            if end and now > end - time.parse_duration("1h"):
                done.append(s)

    # Look back a few stages in case one was cancelled or isn't published yet.
    for s in reversed(done[-4:]):
        ttl = TTL_LIVE if s["date"][:10] == today else TTL_DAY
        rankings = fetch_rankings(year, s["stage"], ttl)
        if rankings.get("itg"):
            return s, rankings
    return None, {}

def fetch_live(year, stage):
    """Returns the race groups on the road, front first, or [] if not racing."""
    for p in fetch("pack-%d-%d" % (year, stage["stage"]), TTL_LIVE):
        groups = p.get("groups")
        if groups and p.get("date", "")[:10] == stage["date"][:10]:
            groups = sorted(groups, key = lambda g: g.get("order", 0))
            if groups[0].get("remainingDistance", 0) > 0:
                return groups
    return []

def fetch_profile(year, stage):
    """Returns [(km, metres)] along the stage, or [] if the route isn't published.

    The race feed has coordinates for each roadbook checkpoint but only gives
    altitudes for summits, so the rest are looked up from Open-Meteo.
    """
    key = "tdf-profile-%d-%d" % (year, stage["stage"])
    cached = cache.get(key)
    if cached:
        return json.decode(cached)

    points = {}
    for c in fetch("checkpointList-%d-%d" % (year, stage["stage"]), TTL_DAY):
        if c.get("latitude") and c.get("longitude") and c.get("length") != None:
            points[c["length"]] = c
    kms = sorted(points.keys())
    if len(kms) < 5:
        return []

    # Open-Meteo accepts at most 100 points per request.
    if len(kms) > 100:
        kms = [kms[i * (len(kms) - 1) // 99] for i in range(100)]
    resp = http.get(
        ELEVATION_API + "?latitude=" + ",".join([str(points[k]["latitude"]) for k in kms]) +
        "&longitude=" + ",".join([str(points[k]["longitude"]) for k in kms]),
        ttl_seconds = TTL_LONG,
    )
    if resp.status_code != 200:
        return []
    heights = json.decode(resp.body(), {}).get("elevation", [])
    if len(heights) != len(kms):
        return []

    profile = []
    for i, k in enumerate(kms):
        height = heights[i]
        for summit in points[k].get("checkpointSummits") or []:
            height = (summit.get("summit") or {}).get("altitude") or height
        profile.append((k, height))
    cache.set(key, json.encode(profile), ttl_seconds = 7 * 86400)
    return profile

# ------------------------------------------------------------- formatting

def plain(text):
    """Strips accents, which the small font can't draw legibly, and title-cases.

    Names are mixed case because the font's capital N looks like an M.
    """
    text = text.upper()
    for a, b in ACCENTS.items():
        text = text.replace(a, b)
    return text.title()

def rider_name(rider):
    """Shortens a rider's surname to fit next to a time gap (10 characters)."""
    name = plain(rider.get("lastnameshort") or rider.get("lastname") or "?")
    for long, short in [("Van Der ", "vd "), ("Van Den ", "vd "), ("Van De ", "vd ")]:
        name = name.replace(long, short)
    return name

def fit_words(label, limit):
    """Shortens text at a word boundary so it isn't cut mid-word."""
    if len(label) <= limit:
        return label
    out = ""
    for w in label.replace("-", " ").split(" "):
        if len(out) + len(w) + 1 > limit:
            break
        out = (out + " " + w).strip()
    return out or label[:limit]

def place(city, limit):
    label = (city or {}).get("label") or "TBA"
    full = plain(PLACES.get(label, label)).removeprefix("Plateau De ") if label != "TBA" else label
    for small in ["En", "Les", "Le", "La", "De", "Des", "Du", "Sur"]:
        full = full.replace("-%s-" % small, "-%s-" % small.lower())
    out = fit_words(full, limit)
    if out != full:
        for small in ["En", "Les", "Le", "La", "De", "Des", "Du", "Sur"]:
            out = out.removesuffix(" " + small.lower()).removesuffix(" " + small)
    return out

def pad2(n):
    return ("0" if n < 10 else "") + str(n)

def gap(seconds):
    seconds = int(seconds)
    if seconds <= 0:
        return "s.t."
    if seconds >= 3600:
        return "%dh%s" % (seconds // 3600, pad2(seconds % 3600 // 60))
    return "%d:%s" % (seconds // 60, pad2(seconds % 60))

def total(ms):
    minutes = int(ms) // 60000
    if minutes < 60:
        return "%d:%s" % (minutes, pad2(int(ms) // 1000 % 60))
    return "%dh%s" % (minutes // 60, pad2(minutes % 60))

def distance(km, metric):
    return "%dkm" % int(km + 0.5) if metric else "%dmi" % int(km * 0.621371 + 0.5)

def altitude(metres, metric):
    return "%dm" % int(metres) if metric else "%dft" % int(metres * 3.28084)

def gain_label(stage, metric):
    """Returns the stage's elevation gain, such as "+17700ft", or "" if unknown."""
    gains = ELEVATION_GAIN.get(stage["date"][:4], [])
    if stage["stage"] > len(gains):
        return ""
    metres = gains[int(stage["stage"]) - 1]
    return "+%dm" % metres if metric else "+%dft" % (int(metres * 3.28084 / 100 + 0.5) * 100)

def stage_time(stage, field):
    if not stage.get(field):
        return None
    return time.parse_time(
        stage["date"][:10] + " " + stage[field],
        "2006-01-02 15:04:05",
        stage.get("timezone") or RACE_TZ,
    )

def days_between(a, b):
    delta = time.parse_time(b, "2006-01-02", "UTC") - time.parse_time(a, "2006-01-02", "UTC")
    return int(delta.hours / 24 + 0.5)

# ------------------------------------------------------------- drawing

def text(content, color = WHITE, font = FONT):
    return render.Text(content, font = font, color = color)

def at(x, y, child):
    return render.Padding(pad = (x, y, 0, 0), child = child)

def spread(left, right, width = WIDTH - 2):
    return render.Box(
        width = width,
        height = 6,
        child = render.Row(
            expanded = True,
            main_align = "space_between",
            children = [left, right],
        ),
    )

def header(left, right, bg = YELLOW, fg = BLACK):
    return render.Stack(children = [
        render.Box(width = WIDTH, height = 7, color = bg),
        at(1, 1, spread(text(left, fg), text(right, fg))),
    ])

def table(head, rows):
    """A header above up to four (position, label, right, label colour) rows."""
    children = [head]
    digits = max([len(row[0]) for row in rows[:4]] + [0])
    indent = 4 * digits + 2 if digits else 0
    for i, (pos, left, right, color) in enumerate(rows[:4]):
        y = 8 + i * 6
        room = (WIDTH - 1 - indent - 4 * len(right)) // 4
        if pos:
            children.append(at(1 + 4 * (digits - len(pos)), y, text(pos, GREY)))
        children.append(at(1 + indent, y, spread(text(left[:room].strip(), color), text(right, GREY), WIDTH - 1 - indent)))
    return render.Stack(children = children)

def jersey(kind):
    base = {"yellow": YELLOW, "green": GREEN, "polka": WHITE, "white": WHITE}[kind]
    children = [
        render.Box(width = 7, height = 2, color = base),
        at(1, 0, render.Box(width = 5, height = 6, color = base)),
        at(3, 0, render.Box(width = 1, height = 1, color = BLACK)),
    ]
    if kind == "polka":
        for x, y in [(0, 1), (2, 1), (4, 1), (6, 1), (1, 3), (3, 3), (5, 3), (2, 5), (4, 5)]:
            children.append(at(x, y, render.Box(width = 1, height = 1, color = RED)))
    return render.Stack(children = children)

def height_at(profile, km):
    prev = profile[0]
    for p in profile:
        if p[0] >= km:
            if p[0] == prev[0]:
                return p[1]
            return prev[1] + (p[1] - prev[1]) * (km - prev[0]) / (p[0] - prev[0])
        prev = p
    return profile[-1][1]

def slope_color(percent):
    if percent >= 6:
        return "#e01010"
    if percent >= 4:
        return "#ff7800"
    if percent >= 2:
        return "#e8c800"
    if percent > -2:
        return "#20a040"
    return "#1870b0"

# ------------------------------------------------------------- screens

def countdown_screen(stages, today):
    first = stages[0]
    days = days_between(today, first["date"][:10])
    return render.Stack(children = [
        header("Tour de France", ""),
        at(0, 8, render.Box(
            width = WIDTH,
            height = 13,
            child = render.Row(cross_align = "end", children = [
                text(str(days), YELLOW, "6x13"),
                at(3, 0, text("day" if days == 1 else "days", WHITE, "tb-8")),
            ]),
        )),
        at(0, 24, render.Box(
            width = WIDTH,
            height = 7,
            child = text(place(first.get("departureCity"), 16), GREY),
        )),
    ])

def stage_screen(stage, today, tz, metric):
    day = stage["date"][:10]
    if day == today:
        when = "Today"
    else:
        when = time.parse_time(day, "2006-01-02", "UTC").format("Jan 2")
    start = stage_time(stage, "startTime")
    kind = STAGE_TYPES.get(stage.get("type"), ("", []))[0]
    return render.Stack(children = [
        header("Stage %d" % stage["stage"], when),
        at(1, 8, text(place(stage.get("departureCity"), 16))),
        at(1, 14, text(place(stage.get("arrivalCity"), 16), YELLOW)),
        at(1, 20, spread(text(kind, RED), text(distance(stage.get("length") or 0, metric)))),
        at(1, 26, text("Start " + start.in_location(tz).format("3:04PM") if start else "Time TBA", GREY)),
    ])

def route_screen(stages, pick, metric):
    """A bar chart of the whole next route, naming one stage finish.

    Bars are coloured and sized by stage type, with the shown stage at full
    brightness.
    """
    bars = []
    for s in stages:
        height, bright, dim = ROUTE_BARS.get(s.get("type"), ROUTE_BARS["PLN"])
        chosen = s["stage"] == pick["stage"]
        bars.append(render.Padding(
            pad = (0, 0, 1, 0),
            child = render.Box(width = 2, height = height, color = bright if chosen else dim),
        ))

    color = ROUTE_BARS.get(pick.get("type"), ROUTE_BARS["PLN"])[1]
    length = distance(pick.get("length") or 0, metric)
    when = time.parse_time(pick["date"][:10], "2006-01-02", "UTC").format("Jan 2")
    return render.Stack(children = [
        header("%s S%d" % (pick["date"][:4], pick["stage"]), when),
        at(1, 8, text(place(pick.get("arrivalCity"), 16), color)),
        at(1, 14, spread(text(length), text(gain_label(pick, metric), GREY))),
        at(0, 21, render.Box(
            width = WIDTH,
            height = 11,
            child = render.Column(
                expanded = True,
                main_align = "end",
                children = [render.Row(cross_align = "end", children = bars)],
            ),
        )),
    ])

def profile_screen(year, stage, metric, label, km_done):
    """Draws the stage silhouette, coloured by steepness.

    If the route isn't published yet, a grey stand-in for the stage type is
    drawn and labelled as such.
    """
    length = stage.get("length") or 0
    profile = fetch_profile(year, stage)
    real = len(profile) > 0
    if not real:
        _, shape = STAGE_TYPES.get(stage.get("type"), STAGE_TYPES["PLN"])
        length = length or 100
        profile = [(length * i / (len(shape) - 1), h) for i, h in enumerate(shape)]
    length = profile[-1][0]

    heights = [height_at(profile, length * x / (WIDTH - 1)) for x in range(WIDTH)]
    low = min(heights)

    # Never zoom in past 600 m of relief, so flat stages look flat.
    scale = 20.0 / max(max(heights) - low, 600)
    step_m = length * 1000.0 / (WIDTH - 1)

    columns = []
    for x in range(WIDTH):
        percent = 100.0 * (heights[x] - heights[max(x - 1, 0)]) / step_m
        color = slope_color(percent) if real else "#505050"
        if km_done and x * length / (WIDTH - 1) < km_done:
            color = "#303030"
        columns.append(render.Box(width = 1, height = 3 + int((heights[x] - low) * scale), color = color))

    if real and gain_label(stage, metric):
        right = gain_label(stage, metric)
    elif real:
        right = altitude(max([p[1] for p in profile]), metric)
    else:
        right = "Route TBA"
    children = [
        at(0, 8, render.Box(
            width = WIDTH,
            height = 24,
            child = render.Column(
                expanded = True,
                main_align = "end",
                children = [render.Row(cross_align = "end", children = columns)],
            ),
        )),
        at(1, 1, spread(
            text(label, YELLOW),
            text(right, GREY),
        )),
    ]
    if km_done:
        x = min(int(km_done / length * (WIDTH - 1)), WIDTH - 1)
        children.append(at(x, 7, render.Box(width = 1, height = 25, color = WHITE)))
        children[1] = at(1, 1, spread(
            text(label, YELLOW),
            text(distance(max(length - km_done, 0), metric) + " left", WHITE),
        ))
    return render.Stack(children = children)

def live_screen(groups, by_bib, metric):
    rows = []
    for i, g in enumerate(groups[:4]):
        name = g.get("name", "")
        bibs = g.get("bibs") or []
        size = int(g.get("size") or len(bibs))
        color = WHITE
        if "Jaune" in name:
            label, color = "yellow", YELLOW
        elif "Vert" in name:
            label, color = "green", GREEN
        elif "Pois" in name:
            label, color = "polka", RED
        elif "Blanc" in name:
            label = "white"
        elif "Peloton" in name:
            label = "peloton"
        elif "Distanc" in name:
            label = "dropped"
        elif i == 0:
            label = "leaders"
        else:
            label = plain(name.removeprefix("Gr. "))
        if size == 1 and bibs:
            label = by_bib.get(int(bibs[0]["bib"]), {}).get("name", label)
        elif size > 1:
            label = "%d %s" % (size, label)
        rows.append(("", label, "lead" if i == 0 else gap(g.get("relative", 0)), color))
    to_go = groups[0]["remainingDistance"] / 1000.0
    return table(header("Live", distance(to_go, metric) + " to go", RED, WHITE), rows)

def standings_rows(entries, by_id, first):
    rows = []
    for e in entries[first:first + 4]:
        rider = by_id.get(ref_id(e.get("$rider")), {"name": "?"})
        pos = int(e["position"])
        right = total(e["absolute"]) if pos == 1 else gap(e.get("relative", 0) / 1000)
        rows.append((str(pos), rider["name"], right, YELLOW if pos == 1 else WHITE))
    return rows

def result_screen(stage, rankings, by_id, first):
    rows = []
    if stage.get("type") == "EQU":
        for e in rankings.get("ete", [])[first:first + 4]:
            # Each team is represented by one of its riders.
            team = by_id.get(ref_id(e.get("$rider")), {}).get("team_name", "?")
            pos = int(e["position"])
            right = total(e["absolute"]) if pos == 1 else gap(e.get("relative", 0) / 1000)
            rows.append((str(pos), fit_words(team, 10), right, YELLOW if pos == 1 else WHITE))
    else:
        rows = standings_rows(rankings.get("ite", []), by_id, first)
    if not rows:
        return None
    return table(header("Stage %d" % stage["stage"], "Result", "#0060c0", WHITE), rows)

def gc_screens(year, stage, rankings, by_id, count, final):
    right = str(year) if final else "Stg %d" % stage["stage"]
    return [
        table(header("GC", right), standings_rows(rankings["itg"], by_id, first))
        for first in range(0, min(count, len(rankings["itg"])), 4)
    ]

def jersey_screen(rankings, by_id):
    rows = []
    for i, (kind, color) in enumerate(JERSEYS):
        entries = rankings.get(kind)
        if not entries:
            continue
        rider = by_id.get(ref_id(entries[0].get("$rider")), {"name": "?", "team": ""})
        y = i * 8 + 1
        rows.append(at(0, y, jersey(color)))
        rows.append(at(9, y, spread(text(rider["name"][:10]), text(rider["team"], GREY, "CG-pixel-3x5-mono"), 55)))
    return render.Stack(children = rows) if rows else None

# ---------------------------------------------------------------- main

def current_time(config):
    # "now" is a development override, e.g. now=2026-07-18T19:00:00+02:00
    override = config.get("now")
    now = time.parse_time(override) if override else time.now()
    return now.in_location(RACE_TZ)

def build_screens(config, now):
    tz = config.get("timezone") or (time.tz() if hasattr(time, "tz") else "America/New_York")
    metric = config.get("units", "mi") == "km"

    # Either a rotation of everything, or one screen that gets all the time to
    # itself and so can go into more depth.
    page = config.get("page", "all")
    alone = page != "all"
    gc_count = int(config.get("gc_count", "4"))
    today = now.format("2006-01-02")
    show = lambda name: name == page if alone else config.bool("show_" + name, True)

    year = now.year
    stages = fetch_stages(year)
    started = len(stages) > 0 and today >= stages[0]["date"][:10]
    finished = started and today > stages[-1]["date"][:10]
    racing = started and not finished

    # Outside the race, look back at the last edition and ahead to the next one.
    upcoming = [] if racing else (fetch_stages(year + 1) if finished else stages)
    if started:
        res_year, res_stages = year, stages
    else:
        res_year, res_stages = year - 1, fetch_stages(year - 1)

    past = config.get("offseason_year", "latest")
    if not racing and past != "latest" and int(past) != res_year:
        res_year = int(past)
        res_stages = fetch_stages(res_year)

    by_id, by_bib = fetch_people(res_year)
    res_stage, rankings = latest_results(res_year, res_stages, now)
    screens = []

    if racing:
        # Today's stage or, on a rest day or once it's finished, the next one.
        ahead = [s for s in stages if s["date"][:10] >= today and not s.get("isCancelled")]
        if res_stage:
            ahead = [s for s in ahead if s["stage"] > res_stage["stage"]]
        stage = ahead[0] if ahead else None
        groups = []
        if stage:
            start = stage_time(stage, "startTime")
            if stage["date"][:10] == today and start and now >= start:
                groups = fetch_live(year, stage)
            if groups and (show("live") or page == "stage"):
                screens.append(live_screen(groups, by_bib, metric))
            elif not groups and show("stage"):
                screens.append(stage_screen(stage, today, tz, metric))
            if show("profile"):
                km_done = groups[0].get("completedDistance", 0) / 1000.0 if groups else 0
                screens.append(profile_screen(year, stage, metric, "Stg %d" % stage["stage"], km_done))
    else:
        if upcoming and show("countdown"):
            screens.append(countdown_screen(upcoming, now.in_location(tz).format("2006-01-02")))
        if upcoming and show("preview"):
            # Step through the next route, moving on every five minutes.
            count = 5 if alone else 1
            for i in range(count):
                pick = upcoming[(now.unix // 300 * count + i) % len(upcoming)]
                screens.append(route_screen(upcoming, pick, metric))
        if show("profile") and res_stages:
            # Off-season: a different stage of the last edition each day, or a
            # few at a time when this is the only screen.
            first = now.unix // 300 * 3 if alone else now.unix // 86400
            for i in range(3 if alone else 1):
                pick = res_stages[(first + i) % len(res_stages)]
                label = "'%s S%d" % (str(res_year)[2:], pick["stage"])
                screens.append(profile_screen(res_year, pick, metric, label, 0))

    if res_stage:
        if show("gc"):
            screens.extend(gc_screens(res_year, res_stage, rankings, by_id, gc_count, not racing))
        if show("jerseys"):
            screens.append(jersey_screen(rankings, by_id))
        if racing and show("result"):
            for first in range(0, 12 if alone else 4, 4):
                screens.append(result_screen(res_stage, rankings, by_id, first))
    return [s for s in screens if s]

def main(config):
    now = current_time(config)
    screens = build_screens(config, now)
    if not screens:
        return []

    # Frames past the app's display time are dropped, so share the time out and
    # rotate through the screens over successive renders if they can't all fit.
    # Pixlet v0.53 can't report the display time, so always rotate.
    known = hasattr(canvas, "max_duration_ms")
    limit = (canvas.max_duration_ms() if known else 0) or 15000
    fit = max(limit // 2500, 1)
    if not known and config.get("page", "all") == "all":
        first = now.unix // 60 % len(screens)
        screens = screens[first:] + screens[:first]
    elif len(screens) > fit:
        first = now.unix // 60 * fit % len(screens)
        screens = (screens[first:] + screens[:first])[:fit]
    delay = min(limit // len(screens), 5000)

    return render.Root(
        delay = delay,
        show_full_animation = True,
        child = render.Animation(children = [
            render.Box(width = WIDTH, height = HEIGHT, child = render.Stack(children = [
                render.Box(width = WIDTH, height = HEIGHT),
                s,
            ]))
            for s in screens
        ]),
    )

def toggle(name, label, desc):
    return schema.Toggle(id = "show_" + name, name = label, desc = desc + " Applies to All screens.", icon = "eye", default = True)

def get_schema():
    return schema.Schema(
        version = "1",
        fields = [
            schema.Dropdown(
                id = "page",
                name = "Screen",
                desc = "Rotate through every screen, or show just one. Add the app more than once to give screens their own slot.",
                icon = "tv",
                default = "all",
                options = [
                    schema.Option(display = "All screens", value = "all"),
                    schema.Option(display = "Today's stage and live gaps", value = "stage"),
                    schema.Option(display = "Stage profile", value = "profile"),
                    schema.Option(display = "Stage result", value = "result"),
                    schema.Option(display = "General classification", value = "gc"),
                    schema.Option(display = "Jersey leaders", value = "jerseys"),
                    schema.Option(display = "Countdown", value = "countdown"),
                    schema.Option(display = "Next Tour preview", value = "preview"),
                ],
            ),
            schema.Dropdown(
                id = "units",
                name = "Distance",
                desc = "Units for distances.",
                icon = "ruler",
                default = "mi",
                options = [
                    schema.Option(display = "Miles", value = "mi"),
                    schema.Option(display = "Kilometres", value = "km"),
                ],
            ),
            schema.Dropdown(
                id = "gc_count",
                name = "GC riders",
                desc = "How many riders to show in the general classification.",
                icon = "listOl",
                default = "4",
                options = [
                    schema.Option(display = "Top 4", value = "4"),
                    schema.Option(display = "Top 8", value = "8"),
                    schema.Option(display = "Top 12", value = "12"),
                    schema.Option(display = "Top 20", value = "20"),
                ],
            ),
            schema.Dropdown(
                id = "offseason_year",
                name = "Off-season results",
                desc = "Which Tour to look back on outside of July.",
                icon = "calendar",
                default = "latest",
                options = [
                    schema.Option(display = "Latest Tour", value = "latest"),
                    schema.Option(display = "2025", value = "2025"),
                ],
            ),
            toggle("live", "Live gaps", "Groups on the road while a stage is running."),
            toggle("stage", "Next stage", "Route, type, distance and start time."),
            toggle("profile", "Stage profile", "Elevation profile of the stage."),
            toggle("result", "Stage result", "Top finishers of the latest stage."),
            toggle("gc", "General classification", "Overall standings."),
            toggle("jerseys", "Jersey leaders", "Yellow, green, polka dot and white jerseys."),
            toggle("preview", "Next Tour preview", "Stages of the upcoming route, in the off-season."),
            toggle("countdown", "Countdown", "Days until the next Tour, in the off-season."),
        ],
    )
