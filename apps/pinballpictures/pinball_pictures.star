"""
Applet: Pinball Pictures
Summary: Pixelated pinball backglasses
Description: Shows a random pinball backglass from the Open Pinball Database, boiled down to a
    hyper-pixelated version and panned slowly from top to bottom.
Author: coreyhulse

Settings: filters (type, display, years, manufacturer, designer, artist) choose which machines can come up;
the machine's name can be shown above or below the backglass, panning with it.
Data: tronbyt.json built by pinball_utils (format v2, see pinball_utils/manifest.py; v1 still reads).
One row per OPDB machine; a machine with special editions (OPDB aliases) has several images, and one is
picked at random.
"""

load("encoding/json.star", "json")
load("http.star", "http")
load("random.star", "random")
load("render.star", "canvas", "render")
load("schema.star", "schema")
load("time.star", "time")

# The query string changes only the cache key: bump it when the file format changes, so devices drop a
# cached copy of the old format at once instead of after DATA_TTL.
DATA_URL = "https://pinballspinner.com/utils/tronbyt.json?format=2"
DATA_TTL = 86400  # the list changes weekly at most
IMAGE_TTL = 604800  # a machine's image only changes if OPDB swaps it

FRAME_MS = 100  # one pixel of pan per frame
HOLD_MS = 1500  # pause at the top and at the bottom
DEFAULT_DWELL_MS = 15000

# Monospaced fonts, so the app can word-wrap and know the banner's height before rendering.
# (font, glyph width, line height)
FONT_1X = ("tom-thumb", 4, 6)
FONT_2X = ("6x10", 6, 10)
NAME_COLOR = "#ffffff"
DETAIL_COLOR = "#a0a0a0"
BANNER_BG = "#000000"

# Bluehost's firewall refuses Go's default user agent (406), so name the app instead.
HEADERS = {"User-Agent": "PinballPictures/1.0 (Tronbyt app; +https://pinballspinner.com)"}

# Row fields of tronbyt.json v2.
ID, NAME, MFR, YEAR, TYPE, DISPLAY, DESIGNERS, ARTISTS, IMAGES = 0, 1, 2, 3, 4, 5, 6, 7, 8

# OPDB display values, in the order the settings list them, with their labels.
DISPLAYS = [
    ("lights", "Lights"),
    ("reels", "Score reels"),
    ("alphanumeric", "Alphanumeric"),
    ("cga", "Video"),
    ("dmd", "Dot Matrix"),
    ("lcd", "LCD"),
]

ALL = "all"
OTHER_MFR = "__other__"  # every manufacturer not in the tier 1 list
PICK_MFR = "__pick__"  # choose one from a second list of the others
CUSTOM_YEARS = "custom"
MULTI_DISPLAY = "multi"  # pick several displays with switches

# ---- data ---------------------------------------------------------------------------

def fetch(url, ttl):
    res = http.get(url = url, headers = HEADERS, ttl_seconds = ttl)
    if res.status_code != 200:
        return None
    return res.body()

def load_data(config = None):
    url = (config.get("data_url") if config else None) or DATA_URL  # data_url: for testing only
    body = fetch(url, DATA_TTL)
    if body == None:
        return None
    data = json.decode(body)
    if data.get("v", 1) == 1:
        data = upgrade_v1(data)
    return data

def upgrade_v1(data):
    """Read a v1 file (one row per entry, no credits) as v2, so the app works before the data is rebuilt."""
    rows = [[r[0], r[2], r[3], r[4], r[5], r[6], [], [], [[r[0], None, r[7]]]] for r in data.get("m") or []]
    mfrs = data.get("mfr") or []
    return {
        "v": 2,
        "img": data.get("img"),
        "widths": data.get("widths"),
        "mfr": mfrs,
        "tier1": list(range(len(mfrs))),
        "designers": [],
        "artists": [],
        "m": rows,
    }

def year_span(rows):
    years = [r[YEAR] for r in rows if r[YEAR]]
    if not years:
        return 1947, 2026
    return min(years), max(years)

# ---- filters --------------------------------------------------------------------------

def int_or(value, fallback):
    if value == None or not str(value).isdigit():
        return fallback
    return int(value)

def year_filter(config, rows):
    """(first, last) year allowed, or None for all years."""
    choice = config.get("years", ALL)
    if choice == ALL:
        return None
    if choice == CUSTOM_YEARS:
        lo, hi = year_span(rows)
        first = int_or(config.get("year_start"), lo)
        last = int_or(config.get("year_end"), hi)
        return (min(first, last), max(first, last))
    decade = int_or(choice, None)
    if decade == None:
        return None
    return (decade, decade + 9)

def mfr_filter(config, data):
    """The set of manufacturer indexes allowed, or None for all."""
    mfrs = data.get("mfr") or []
    choice = config.get("manufacturer", ALL)
    if choice == ALL:
        return None
    tier1 = {i: True for i in data.get("tier1") or []}
    if choice == OTHER_MFR:
        return {i: True for i in range(len(mfrs)) if i not in tier1}
    if choice == PICK_MFR:
        choice = config.get("manufacturer_other", ALL)
        if choice == ALL:
            return {i: True for i in range(len(mfrs)) if i not in tier1}
    return {i: True for i in range(len(mfrs)) if mfrs[i] == choice}

def person_filter(config, key, names):
    """The index of the chosen person, -1 if the name is not in the data, or None for anyone."""
    choice = config.get(key, ALL)
    if choice == ALL:
        return None
    return names.index(choice) if choice in names else -1

def display_filter(config):
    """The set of displays allowed, or None for all."""
    choice = config.get("display", ALL)
    if choice == ALL:
        return None
    if choice == MULTI_DISPLAY:
        chosen = {d: True for d, _ in DISPLAYS if config.bool("display_" + d, True)}
        return None if len(chosen) == len(DISPLAYS) else chosen
    return {choice: True}

def matches(rows, config, data):
    kind = config.get("type", ALL)
    displays = display_filter(config)
    years = year_filter(config, rows)
    mfrs = mfr_filter(config, data)
    designer = person_filter(config, "designer", data.get("designers") or [])
    artist = person_filter(config, "artist", data.get("artists") or [])

    out = []
    for r in rows:
        if kind != ALL and r[TYPE] != kind:
            continue
        if displays != None and r[DISPLAY] not in displays:
            continue
        if years != None and (not r[YEAR] or r[YEAR] < years[0] or r[YEAR] > years[1]):
            continue
        if mfrs != None and r[MFR] not in mfrs:
            continue
        if designer != None and designer not in r[DESIGNERS]:
            continue
        if artist != None and artist not in r[ARTISTS]:
            continue
        out.append(r)
    return out

# ---- drawing --------------------------------------------------------------------------

def error_screen(msg):
    return render.Root(
        child = render.Box(
            child = render.WrappedText(content = msg, font = "tom-thumb", color = "#f66", align = "center"),
        ),
    )

def wrap(text, max_chars):
    """Word-wrap text into lines of at most max_chars, splitting words that are too long."""
    lines, line = [], ""
    for word in text.split(" "):
        if len(word) > max_chars:
            # Starlark has no while loop: cut an over-long word into full-width pieces.
            if line:
                lines.append(line)
                line = ""
            pieces = [word[i:i + max_chars] for i in range(0, len(word), max_chars)]
            lines.extend(pieces[:-1])
            word = pieces[-1]
        if not word:
            continue
        if not line:
            line = word
        elif len(line) + 1 + len(word) <= max_chars:
            line = line + " " + word
        else:
            lines.append(line)
            line = word
    if line:
        lines.append(line)
    return lines

def banner(lines, width, font):
    """Lines of (text, color) as a block of centred text. Returns (widget, height)."""
    face, glyph_w, line_h = font
    max_chars = (width - 4) // glyph_w  # keep a pixel or two clear at each edge
    rows = []
    for text, color in lines:
        rows += [(l, color) for l in wrap(text, max_chars)]
    pad = 1 if width == 64 else 2
    height = len(rows) * line_h + 2 * pad
    widget = render.Box(
        width = width,
        height = height,
        color = BANNER_BG,
        child = render.Column(
            cross_align = "center",
            children = [render.Text(content = l, font = face, color = c, height = line_h) for l, c in rows],
        ),
    )
    return widget, height

def label_lines(contents, name, maker, year):
    """What the banner says, for each Contents choice."""
    if contents == "year":
        return [(year, NAME_COLOR)] if year else []
    parts = []
    if contents in ("name_mfr", "name_year_mfr"):
        parts.append(maker)
    if contents in ("name_year", "name_year_mfr"):
        parts.append(year)
    details = " ".join([p for p in parts if p])  # e.g. "Williams 1992"
    lines = [(name, NAME_COLOR)] if name else []
    if details:
        lines.append((details, DETAIL_COLOR))
    return lines

def pan_frames(img, img_h, view_h, dwell_ms):
    """Frames that show the content's top, pan down to its bottom, pause, and pan back up to the top,
    within the dwell time."""
    travel = img_h - view_h
    if travel <= 0:
        # Shorter than the display: centre it, no movement.
        return [render.Padding(pad = (0, (view_h - img_h) // 2, 0, 0), child = img)]

    hold = HOLD_MS // FRAME_MS
    budget = dwell_ms // FRAME_MS - 3 * hold  # holds at the top, the bottom, and the top again

    # Move more than a pixel a frame only when a tall image would not make the round trip in time.
    step = 1
    if budget > 0 and 2 * travel > budget:
        step = (2 * travel + budget - 1) // budget

    down = []
    y = 0
    for _ in range(travel):
        y = min(travel, y + step)
        down.append(y)
        if y == travel:
            break
    up = [o for o in down[::-1][1:]] + [0]  # back the same way, ending at the top

    offsets = [0] * hold + down + [travel] * hold + up + [0] * hold

    return [render.Padding(pad = (0, -o, 0, 0), child = img) for o in offsets]

# ---- app ------------------------------------------------------------------------------

def main(config):
    data = load_data(config)
    if data == None:
        return error_screen("Backglass list unavailable")
    rows = data.get("m") or []
    if not rows:
        return error_screen("No backglasses yet")
    rows = matches(rows, config, data)
    if not rows:
        return error_screen("No machines match your filters")

    # A 2x (128 wide) display gets the 128 image; everything else gets 64.
    width = 128 if canvas_is_2x() else 64
    widths = data.get("widths") or [64, 128]
    wi = widths.index(width) if width in widths else 0
    width = widths[wi]

    # One machine, then one of its images (its own backglass or a special edition's).
    random.seed(time.now().unix // 15)
    row = rows[random.number(0, len(rows) - 1)]
    images = row[IMAGES]
    image_id, image_name, heights = images[random.number(0, len(images) - 1)]
    img_h = heights[wi]
    url = data["img"].replace("{w}", str(width)).replace("{id}", image_id)
    src = fetch(url, IMAGE_TTL)
    if src == None or img_h == None:
        return error_screen("Image unavailable")

    view_h = canvas.height()  # 32 classic, 64 on 2x and square panels
    content, content_h = render.Image(src = src, width = width), img_h

    position = config.get("name_position", "off")
    if position in ("top", "bottom"):
        mfrs = data.get("mfr") or []
        maker = mfrs[row[MFR]] if row[MFR] >= 0 and row[MFR] < len(mfrs) else ""
        year = str(row[YEAR]) if row[YEAR] else ""
        lines = label_lines(config.get("contents", "name_year_mfr"), image_name or row[NAME] or "", maker, year)
        if lines:
            label, label_h = banner(lines, width, FONT_2X if width == 128 else FONT_1X)
            parts = [label, content] if position == "top" else [content, label]
            content, content_h = render.Column(children = parts), content_h + label_h

    frames = pan_frames(content, content_h, view_h, canvas_max_ms())

    return render.Root(
        delay = FRAME_MS,
        show_full_animation = True,
        child = render.Box(
            width = width,
            height = view_h,
            child = render.Animation(children = frames) if len(frames) > 1 else frames[0],
        ),
    )

def canvas_is_2x():
    # canvas is a Tronbyt pixlet module; the old Tidbyt pixlet lacks it.
    return canvas.is2x()

def canvas_max_ms():
    ms = canvas.max_duration_ms()
    return ms if ms > 0 else DEFAULT_DWELL_MS

# ---- settings -------------------------------------------------------------------------

def options(pairs):
    return [schema.Option(display = d, value = v) for d, v in pairs]

# Tronbyt's settings page adds schema.Generated fields at the end of the form, not under the setting that
# opens them, so every follow-up setting is always shown in place and says when it applies.

def contents_field():
    return schema.Dropdown(
        id = "contents",
        name = "Machine Name Contents",
        desc = "Used when Machine name is Top or Bottom.",
        icon = "tag",
        default = "name_year_mfr",
        options = options([
            ("Name", "name"),
            ("Name + year", "name_year"),
            ("Name + manufacturer", "name_mfr"),
            ("Name + year + manufacturer", "name_year_mfr"),
            ("Year", "year"),
        ]),
    )

def display_fields():
    return [
        schema.Toggle(id = "display_" + d, name = "Multi-Select: " + label, desc = "", icon = "tv", default = True)
        for d, label in DISPLAYS
    ]

def year_fields(lo, hi):
    years = options([(str(y), str(y)) for y in range(lo, hi + 1)])
    return [
        schema.Dropdown(id = "year_start", name = "Start year", desc = "Used when Years is Custom range.", icon = "calendar", default = str(lo), options = years),
        schema.Dropdown(id = "year_end", name = "End year", desc = "Used when Years is Custom range.", icon = "calendar", default = str(hi), options = years),
    ]

def other_mfr_field(others):
    return schema.Dropdown(
        id = "manufacturer_other",
        name = "Other manufacturer",
        desc = "Used when Manufacturer is \"Pick a manufacturer not listed\".",
        icon = "industry",
        default = ALL,
        options = options([("All of these", ALL)] + [(m, m) for m in others]),
    )

def get_schema():
    data = load_data() or {}
    rows = data.get("m") or []
    mfrs = data.get("mfr") or []
    tier1_index = {i: True for i in data.get("tier1") or []}
    tier1 = [mfrs[i] for i in range(len(mfrs)) if i in tier1_index]
    others = [mfrs[i] for i in range(len(mfrs)) if i not in tier1_index]
    designers = data.get("designers") or []
    artists = data.get("artists") or []

    lo, hi = year_span(rows)
    decades = [("%ds" % d, str(d)) for d in range(lo - lo % 10, hi + 1, 10)]

    fields = [
        schema.Dropdown(
            id = "name_position",
            name = "Machine name",
            desc = "Show the machine's name above or below the backglass. It pans with the picture.",
            icon = "font",
            default = "off",
            options = options([("Off", "off"), ("Top", "top"), ("Bottom", "bottom")]),
        ),
        contents_field(),
        schema.Dropdown(
            id = "type",
            name = "Type",
            desc = "Electromechanical or solid state machines.",
            icon = "gears",
            default = ALL,
            options = options([("All", ALL), ("Electromechanical", "em"), ("Solid State", "ss")]),
        ),
        schema.Dropdown(
            id = "display",
            name = "Display Type",
            desc = "One kind of score display, or Multi-Select to use the switches below.",
            icon = "tv",
            default = ALL,
            options = options([("All", ALL)] + [(label, d) for d, label in DISPLAYS] + [("Multi-Select", MULTI_DISPLAY)]),
        ),
    ]
    fields += display_fields()
    fields.append(
        schema.Dropdown(
            id = "years",
            name = "Years",
            desc = "One decade, or Custom range to use the start and end years below.",
            icon = "calendar",
            default = ALL,
            options = options([("All years", ALL)] + decades + [("Custom range", CUSTOM_YEARS)]),
        ),
    )
    fields += year_fields(lo, hi)
    fields += [
        schema.Dropdown(
            id = "manufacturer",
            name = "Manufacturer",
            desc = "One manufacturer, or the ones not listed.",
            icon = "industry",
            default = ALL,
            options = options(
                [("All", ALL)] + [(m, m) for m in tier1] +
                [("All other manufacturers", OTHER_MFR), ("Pick a manufacturer not listed", PICK_MFR)],
            ),
        ),
        other_mfr_field(others),
        schema.Dropdown(
            id = "designer",
            name = "Designer",
            desc = "Only machines this person designed.",
            icon = "penRuler",
            default = ALL,
            options = options([("All", ALL)] + [(p, p) for p in designers]),
        ),
        schema.Dropdown(
            id = "artist",
            name = "Artist",
            desc = "Only machines this person did the art for.",
            icon = "paintbrush",
            default = ALL,
            options = options([("All", ALL)] + [(p, p) for p in artists]),
        ),
    ]
    return schema.Schema(version = "1", fields = fields)
