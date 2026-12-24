"""
Applet: Passover
Summary: Passover Countdown & Celebration
Description: Shows countdown to Passover or which day of the 8-day celebration it is
Author: jvivona
"""

load("encoding/json.star", "json")
load("images/cup.png", CUP = "file")
load("images/star.png", STAR = "file")
load("re.star", "re")
load("render.star", "canvas", "render")
load("schema.star", "schema")
load("sunrise.star", "sunrise")
load("time.star", "time")

# 2x (128x64) adds a Star of David + Kiddush cup and an expanded date line;
# 1x (64x32) is unchanged.
IS2X = canvas.is2x()

# The middle block of the 1x layouts: a tom-thumb line, a 1px gap and a 6x13
# line.
MIDDLE_HEIGHT = 21

STAR_IMG = STAR.readall()
CUP_IMG = CUP.readall()

# Gregorian date of the EVE of Passover: the first seder is that evening
# (15 Nisan begins at sunset). A Hebrew day begins at sunset, so the holiday
# is judged by the effective date (see effective_date), not the calendar date.
PASSOVER_EVES = [
    (2026, 4, 1),
    (2027, 4, 21),
    (2028, 4, 10),
    (2029, 3, 30),
    (2030, 4, 17),
    (2031, 4, 7),
    (2032, 3, 26),
    (2033, 4, 13),
    (2034, 4, 3),
    (2035, 4, 23),
    (2036, 4, 11),
]

# Used when no location is set or the sun does not set (polar day/night).
FALLBACK_SUNSET_HOUR = 18

COORD_PATTERN = r"^\s*[-+]?\d+(\.\d+)?\s*$"

def parse_coord(value, limit):
    # A schema.Location sends lat/lng as strings; reject anything that is not
    # a plain number within range rather than letting float() fail.
    if type(value) == "int" or type(value) == "float":
        v = float(value)
    elif type(value) == "string" and re.match(COORD_PATTERN, value):
        v = float(value.strip())
    else:
        return None
    if v < -limit or v > limit:
        return None
    return v

def read_location(config):
    # Returns (lat, lng, timezone); lat/lng are None when no usable location
    # is configured.
    raw = config.get("location")
    loc = json.decode(raw, default = None) if raw else None
    if type(loc) != "dict":
        return None, None, time.tz()
    tz = loc.get("timezone")
    if type(tz) != "string" or not time.is_valid_timezone(tz):
        tz = time.tz()
    lat = parse_coord(loc.get("lat"), 90)
    lng = parse_coord(loc.get("lng"), 180)
    if lat == None or lng == None:
        return None, None, tz
    return lat, lng, tz

def calendar_date(t):
    # The local calendar date of t, at midnight UTC so date gaps are exact
    # multiples of 24h.
    return time.time(year = t.year, month = t.month, day = t.day, location = "UTC")

def effective_date(now, tz, lat, lng):
    # The local date, plus one day once today's sunset has passed. `now` is
    # already in `tz`, so the sunset is looked up for the local date.
    sunset = None
    if lat != None:
        sunset = sunrise.sunset(lat, lng, now)
    if sunset == None:
        sunset = time.time(
            year = now.year,
            month = now.month,
            day = now.day,
            hour = FALLBACK_SUNSET_HOUR,
            location = tz,
        )
    date = calendar_date(now)
    if now >= sunset:
        return date + time.parse_duration("24h")
    return date

def days_between(start, end):
    # Whole days from start to end; both are midnight-UTC dates.
    if end >= start:
        return int((end - start).hours) // 24
    return -(int((start - end).hours) // 24)

# Hebrew text for Passover
PASSOVER_HEBREW = "פסח"
CHAG_SAMEACH = "חג שמח"

# 64x32 merges the two Hebrew lines into one greeting (Chag Pesach Sameach).
CHAG_PESACH_SAMEACH = "חג פסח שמח"

def is_square():
    # Square (64x64) panels share the 1x code path with 64x32; tell them
    # apart by shape, never by height (128x64 is also 64 tall).
    w, h = canvas.size()
    return h == w

def main(config):
    lat, lng, tz = read_location(config)
    now = time.now().in_location(tz)
    today = calendar_date(now)
    effective = effective_date(now, tz, lat, lng)

    # Days since the eve: 1..8 is the holiday (1 = First Seder). Past day 8,
    # move on to the next year's Passover.
    for year, month, day in PASSOVER_EVES:
        eve = time.time(year = year, month = month, day = day, location = "UTC")
        day_of_passover = days_between(eve, effective)
        if day_of_passover >= 1 and day_of_passover <= 8:
            return render_during_passover(day_of_passover)
        if day_of_passover <= 0:
            return render_countdown(year, eve, days_between(today, eve))

    return render_default()

# --- 2x sprite helpers -------------------------------------------------------

def top_row_2x(with_cup):
    """Star of David + Hebrew word, optionally flanked by the Kiddush cup."""
    children = [
        render.Image(src = STAR_IMG),
        render.Box(width = 5, height = 1),
        render.Text(content = PASSOVER_HEBREW, font = "6x13", color = "#FFD700"),
    ]
    if with_cup:
        children.append(render.Box(width = 5, height = 1))
        children.append(render.Image(src = CUP_IMG))
    return render.Row(
        main_align = "center",
        cross_align = "center",
        children = children,
    )

def frame_2x(children):
    return render.Root(
        child = render.Box(
            width = 128,
            height = 64,
            child = render.Column(
                expanded = True,
                main_align = "space_evenly",
                cross_align = "center",
                children = children,
            ),
        ),
    )

# --- During Passover ---------------------------------------------------------

def render_during_passover(day_of_passover):
    """Render display during Passover showing which day it is (1-8)"""

    # Day names for the 8 days
    day_names = [
        "First Seder",
        "Second Seder",
        "Third Day",
        "Fourth Day",
        "Fifth Day",
        "Sixth Day",
        "Seventh Day",
        "Eighth Day",
    ]

    day_name = day_names[day_of_passover - 1]

    if IS2X:
        return frame_2x([
            top_row_2x(True),
            render.Text(content = CHAG_SAMEACH, font = "6x13", color = "#87CEEB"),
            render.Text(content = day_name, font = "5x8", color = "#FFFFFF"),
            render.Row(
                main_align = "center",
                cross_align = "center",
                children = [
                    render.Text(content = "Day ", font = "tb-8", color = "#98D8C8"),
                    render.Text(content = str(day_of_passover), font = "tb-8", color = "#FFD700"),
                    render.Text(content = " of 8", font = "tb-8", color = "#98D8C8"),
                ],
            ),
        ])

    if not is_square():
        return render_during_passover_64x32(day_of_passover, day_name)

    # The 1x box takes the panel height so the expanded column has rows to
    # spread into on a square panel.
    return render.Root(
        child = render.Box(
            height = canvas.height(),
            child = render.Column(
                expanded = True,
                main_align = "space_between",
                cross_align = "center",
                children = [
                    # Top section with Hebrew
                    render.Box(
                        height = 8,
                        child = render.Text(
                            content = PASSOVER_HEBREW,
                            font = "6x13",
                            color = "#FFD700",
                        ),
                    ),
                    # Middle section with celebration text
                    # boxed: a bare nested Column here defeats the parent's
                    # space_between and clips the layout at 32 rows
                    render.Box(
                        height = MIDDLE_HEIGHT,
                        child = render.Column(
                            main_align = "center",
                            cross_align = "center",
                            children = [
                                render.Text(
                                    content = "חג שמח",
                                    font = "6x13",
                                    color = "#87CEEB",
                                ),
                                render.Box(height = 2),
                                render.Text(
                                    content = day_name,
                                    font = "tom-thumb",
                                    color = "#FFFFFF",
                                ),
                            ],
                        ),
                    ),
                    # Bottom section with day number
                    render.Box(
                        height = 12,
                        child = render.Row(
                            main_align = "center",
                            cross_align = "center",
                            children = [
                                render.Text(
                                    content = "Day ",
                                    font = "tb-8",
                                    color = "#98D8C8",
                                ),
                                render.Text(
                                    content = str(day_of_passover),
                                    font = "tb-8",
                                    color = "#FFD700",
                                ),
                                render.Text(
                                    content = " of 8",
                                    font = "tb-8",
                                    color = "#98D8C8",
                                ),
                            ],
                        ),
                    ),
                ],
            ),
        ),
    )

def render_during_passover_64x32(day_of_passover, day_name):
    """64x32: the greeting on one line, then the day name and day number."""
    return render.Root(
        child = render.Box(
            width = 64,
            height = 32,
            child = render.Column(
                expanded = True,
                main_align = "start",
                cross_align = "center",
                children = [
                    # 6x13 Hebrew has no ink in its top 5 rows; trimming one
                    # leaves 4 blank rows above and below the block
                    render.Padding(
                        pad = (0, -1, 0, 0),
                        child = render.Text(
                            content = CHAG_PESACH_SAMEACH,
                            font = "6x13",
                            color = "#87CEEB",
                        ),
                    ),
                    render.Box(height = 1),
                    render.Text(
                        content = day_name,
                        font = "tom-thumb",
                        color = "#FFFFFF",
                    ),
                    render.Box(height = 1),
                    render.Row(
                        children = [
                            render.Text(content = "Day ", font = "tb-8", color = "#98D8C8"),
                            render.Text(content = str(day_of_passover), font = "tb-8", color = "#FFD700"),
                            render.Text(content = " of 8", font = "tb-8", color = "#98D8C8"),
                        ],
                    ),
                ],
            ),
        ),
    )

# --- Countdown ---------------------------------------------------------------

def countdown_row(days_until):
    """Number + day/days, or "Tonight" on the eve itself (before sunset)."""
    if days_until == 0:
        return render.Text(content = "Tonight", font = "6x13", color = "#FFD700")
    unit = "days" if days_until != 1 else "day"
    if IS2X:
        return render.Row(
            cross_align = "center",
            children = [
                render.Text(content = str(days_until), font = "6x13", color = "#FFD700"),
                render.Text(content = " " + unit, font = "6x13", color = "#FFFFFF"),
            ],
        )
    return render.Row(
        main_align = "center",
        children = [
            render.Text(content = str(days_until), font = "6x13", color = "#FFD700"),
            render.Box(width = 2),
            render.Text(content = unit, font = "6x13", color = "#FFFFFF"),
        ],
    )

def render_countdown(year, eve, days_until):
    """Render countdown to the eve of the next Passover (days_until >= 0)"""

    if IS2X:
        # eve is midnight UTC, so formatting it (in UTC) gives the calendar
        # date in every timezone.
        return frame_2x([
            top_row_2x(True),
            countdown_row(days_until),
            render.Column(
                cross_align = "center",
                children = [
                    render.Text(content = eve.format("Monday"), font = "5x8", color = "#FFFFFF"),
                    render.Text(content = eve.format("January 2"), font = "tom-thumb", color = "#FFFFFF"),
                    render.Text(content = str(year), font = "tom-thumb", color = "#98D8C8"),
                ],
            ),
        ])

    if not is_square():
        return render_countdown_64x32(year, days_until)

    # The 1x box takes the panel height so the expanded column has rows to
    # spread into on a square panel.
    return render.Root(
        child = render.Box(
            height = canvas.height(),
            child = render.Column(
                expanded = True,
                main_align = "space_between",
                cross_align = "center",
                children = [
                    # Top section with Hebrew
                    render.Box(
                        height = 12,
                        child = render.Text(
                            content = PASSOVER_HEBREW,
                            font = "6x13",
                            color = "#FFD700",
                        ),
                    ),
                    # Middle section with countdown
                    # boxed: a bare nested Column here defeats the parent's
                    # space_between and clips the layout at 32 rows
                    render.Box(
                        height = MIDDLE_HEIGHT,
                        child = render.Column(
                            main_align = "center",
                            cross_align = "center",
                            children = [
                                render.Text(
                                    content = "Countdown" if days_until > 0 else "Begins",
                                    font = "tom-thumb",
                                    color = "#87CEEB",
                                ),
                                render.Box(height = 1),
                                countdown_row(days_until),
                            ],
                        ),
                    ),
                    # Bottom section with year
                    render.Box(
                        height = 8,
                        child = render.Text(
                            content = str(year),
                            font = "tom-thumb",
                            color = "#98D8C8",
                        ),
                    ),
                ],
            ),
        ),
    )

def render_countdown_64x32(year, days_until):
    """64x32: Hebrew word + year, the label, then the countdown (11+6+13 rows)."""
    return render.Root(
        child = render.Box(
            width = 64,
            height = 32,
            child = render.Column(
                cross_align = "center",
                children = [
                    # 6x13 Hebrew has no ink in its top rows; trim them
                    render.Padding(
                        pad = (0, -2, 0, 0),
                        child = render.Row(
                            children = [
                                render.Text(content = PASSOVER_HEBREW, font = "6x13", color = "#FFD700"),
                                render.Box(width = 3, height = 1),
                                # drop the year onto the Hebrew baseline
                                render.Padding(
                                    pad = (0, 6, 0, 0),
                                    child = render.Text(content = str(year), font = "tom-thumb", color = "#98D8C8"),
                                ),
                            ],
                        ),
                    ),
                    render.Text(
                        content = "Countdown" if days_until > 0 else "Begins",
                        font = "tom-thumb",
                        color = "#87CEEB",
                    ),
                    countdown_row(days_until),
                ],
            ),
        ),
    )

# --- Default -----------------------------------------------------------------

def render_default():
    """Default render if no Passover data available"""
    if IS2X:
        return frame_2x([
            top_row_2x(True),
            render.Text(content = "Passover", font = "6x13", color = "#FFFFFF"),
        ])

    # The 1x box takes the panel height so the expanded column has rows to
    # spread into on a square panel; on 64x32 it is the same 32.
    return render.Root(
        child = render.Box(
            height = canvas.height(),
            child = render.Column(
                expanded = True,
                main_align = "center",
                cross_align = "center",
                children = [
                    render.Text(
                        content = PASSOVER_HEBREW,
                        font = "6x13",
                        color = "#FFD700",
                    ),
                    render.Box(height = 4),
                    render.Text(
                        content = "Passover",
                        font = "tom-thumb",
                        color = "#FFFFFF",
                    ),
                ],
            ),
        ),
    )

def get_schema():
    return schema.Schema(
        version = "1",
        fields = [
            schema.Location(
                id = "location",
                name = "Location",
                desc = "Used to find local sunset, when each day of Passover begins. Without it, 6 PM is used.",
                icon = "locationDot",
            ),
        ],
    )
