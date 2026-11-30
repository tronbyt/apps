load("encoding/json.star", "json")
load("images/candle_image.png", CANDLE_IMAGE_ASSET = "file")
load("images/main_menorah_image.png", MAIN_MENORAH_IMAGE_ASSET = "file")
load("re.star", "re")
load("render.star", "canvas", "render")
load("schema.star", "schema")
load("sunrise.star", "sunrise")
load("time.star", "time")

CANDLE_IMAGE = CANDLE_IMAGE_ASSET.readall()
MAIN_MENORAH_IMAGE = MAIN_MENORAH_IMAGE_ASSET.readall()

# Gregorian date of the EVE: the first candle is lit that evening. A Hebrew
# day begins at sunset, so the holiday is judged by the effective date (see
# effective_date), not the calendar date.
HANUKKAH_FIRST_NIGHTS = {
    2024: (12, 25),
    2025: (12, 14),
    2026: (12, 4),
    2027: (12, 24),
    2028: (12, 12),
    2029: (12, 1),
    2030: (12, 20),
}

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

def first_night(year):
    month, day = HANUKKAH_FIRST_NIGHTS[year]
    return time.time(year = year, month = month, day = day, location = "UTC")

def center_on_square(child):
    # Centre the block on square (64x64) panels only; 64x32 and 2x keep the
    # original top-left layout.
    w, h = canvas.size()
    if h == w:
        return render.Box(width = w, height = h, child = child)
    return child

def main(config):
    lat, lng, tz = read_location(config)
    current_time = time.now().in_location(tz)
    current_year = current_time.year

    if current_year > 2030:
        return render.Root(
            child = center_on_square(render.WrappedText(
                content = "This app only supports years up to 2030.",
                color = "#ff0000",
                font = "CG-pixel-4x5-mono",
            )),
        )

    today = calendar_date(current_time)
    effective = effective_date(current_time, tz, lat, lng)

    # Nights since the eve: 1..8 is the holiday, with that many candles. A
    # Hanukkah that started in late December can still be running in early
    # January; show last year's menorah until it ends.
    eve = None
    if HANUKKAH_FIRST_NIGHTS.get(current_year - 1):
        prev_eve = first_night(current_year - 1)
        prev_night = days_between(prev_eve, effective)
        if prev_night >= 1 and prev_night <= 8:
            eve = prev_eve
    if eve == None:
        eve = first_night(current_year)
    night = days_between(eve, effective)

    if night > 8:
        main_child = render.WrappedText(
            content = "Hanukkah is over for %d.See you next year!" % current_year,
            color = "#0000ff",
            font = "CG-pixel-4x5-mono",
        )
    elif night <= 0:
        # Calendar days to the eve, so the count steps at midnight.
        days = days_between(today, eve)
        if days == 0:
            main_child = render.WrappedText("Hanukkah starts tonight!", font = "tb-8", color = "#0000ff")
        elif days == 1:
            main_child = render.WrappedText("Hanukkah starts tomorrow!", font = "tb-8", color = "#0000ff")
        else:
            main_child = render.WrappedText("Hanukkah starts in %d days!" % days, font = "tb-8", color = "#0000ff")
    else:
        num_candles = night
        candles = []
        offset_widths = [0, 80, 96, 112, 136, 152, 168, 184]
        for i in range(0, num_candles):
            candles.append(render.Box(width = offset_widths[i], height = 32, child = render.Image(src = CANDLE_IMAGE)))
        candles.append(render.Image(src = MAIN_MENORAH_IMAGE))
        main_child = render.Stack(children = candles)

    return render.Root(child = center_on_square(main_child))

def get_schema():
    return schema.Schema(
        version = "1",
        fields = [
            schema.Location(
                id = "location",
                name = "Location",
                desc = "Used to find local sunset, when each night of Hanukkah begins. Without it, 6 PM is used.",
                icon = "locationDot",
            ),
        ],
    )
