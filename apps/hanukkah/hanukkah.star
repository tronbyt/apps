load("images/candle_image.png", CANDLE_IMAGE_ASSET = "file")
load("images/main_menorah_image.png", MAIN_MENORAH_IMAGE_ASSET = "file")
load("render.star", "canvas", "render")
load("time.star", "time")

CANDLE_IMAGE = CANDLE_IMAGE_ASSET.readall()
MAIN_MENORAH_IMAGE = MAIN_MENORAH_IMAGE_ASSET.readall()

# Gregorian date of the FIRST NIGHT (first candle lit that evening). Compared
# against the viewer's local calendar date, so the state changes at local
# midnight rather than at midnight UTC.
HANUKKAH_FIRST_NIGHTS = {
    2024: (12, 25),
    2025: (12, 14),
    2026: (12, 4),
    2027: (12, 24),
    2028: (12, 12),
    2029: (12, 1),
    2030: (12, 20),
}

def days_until_first_night(current_time, year):
    # Whole calendar days from the local date of current_time to the first
    # night of `year`'s Hanukkah. Both dates are built at midnight UTC so the
    # gap is an exact multiple of 24h, free of DST and time-of-day effects.
    month, day = HANUKKAH_FIRST_NIGHTS[year]
    first = time.time(year = year, month = month, day = day, location = "UTC")
    today = time.time(year = current_time.year, month = current_time.month, day = current_time.day, location = "UTC")
    if first >= today:
        return int((first - today).hours) // 24
    return -(int((today - first).hours) // 24)

def center_on_square(child):
    # Centre the block on square (64x64) panels only; 64x32 and 2x keep the
    # original top-left layout.
    w, h = canvas.size()
    if h == w:
        return render.Box(width = w, height = h, child = child)
    return child

def main():
    tz = time.tz()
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

    # A Hanukkah that started in late December can still be running in early
    # January; show last year's menorah until it ends.
    diff = None
    if HANUKKAH_FIRST_NIGHTS.get(current_year - 1):
        prev_diff = days_until_first_night(current_time, current_year - 1)
        if prev_diff >= -8 and prev_diff <= 0:
            diff = prev_diff
    if diff == None:
        diff = days_until_first_night(current_time, current_year)

    if diff < -8:
        main_child = render.WrappedText(
            content = "Hanukkah is over for %d.See you next year!" % current_year,
            color = "#0000ff",
            font = "CG-pixel-4x5-mono",
        )
    elif diff > 0:
        if diff == 1:
            main_child = render.WrappedText("Hanukkah starts tomorrow!", font = "tb-8", color = "#0000ff")
        else:
            main_child = render.WrappedText("Hanukkah starts in %d days!" % diff, font = "tb-8", color = "#0000ff")
    else:
        # First-night date .. first+7: one more candle each night; first+8 is
        # the final day of the holiday and keeps all 8 lit.
        num_candles = min(-diff + 1, 8)
        candles = []
        offset_widths = [0, 80, 96, 112, 136, 152, 168, 184]
        for i in range(0, num_candles):
            candles.append(render.Box(width = offset_widths[i], height = 32, child = render.Image(src = CANDLE_IMAGE)))
        candles.append(render.Image(src = MAIN_MENORAH_IMAGE))
        main_child = render.Stack(children = candles)

    return render.Root(child = center_on_square(main_child))
