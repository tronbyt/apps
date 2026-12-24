"""
Band conditions page for BandWatch.

A sun and moon on the top line head the day and night columns, followed by one
line per band group with its day and night indicator lights. The page reads
only the band conditions interface described in `n0nbh.star`, so it works with
any library that provides it.

API:
    render_bands(conditions): the page for a band conditions dict, or None
"""

load("bitmaps.star", "bitmap")
load("display.star", "COLOR_FAIR", "COLOR_GOOD", "COLOR_MOON", "COLOR_POOR", "COLOR_SUN", "COLOR_UNKNOWN", "place", "text")
load("render.star", "render")

#-------------------------------------------------------------------------------
# Constants
#-------------------------------------------------------------------------------

# Band page layout. Pixels right on the edge of the display can be hard to
# see on some hardware, so the page is centered with a margin on each side.
# Each band row is 7 pixels tall because tb-8 digits are 6 pixels high.
BAND_LABEL_X = 6
BAND_DAY_X = 36
BAND_NIGHT_X = 52
BAND_FIRST_ROW_Y = 5
BAND_ROW_HEIGHT = 7
FONT_DIGIT_TOP = 1  # blank rows above a digit in tb-8

# Band groups from the band conditions interface, top to bottom, with the
# label shown for each.
BAND_ROWS = [
    ("80m-40m", "80-40"),
    ("30m-20m", "30-20"),
    ("17m-15m", "17-15"),
    ("12m-10m", "12-10"),
]

# Indicator lights for each rating in the band conditions interface: solid
# discs colored by rating, and a grey outline for an unknown rating.
LIGHTS = {
    "good": ("light_rated", COLOR_GOOD),
    "fair": ("light_rated", COLOR_FAIR),
    "poor": ("light_rated", COLOR_POOR),
    "unknown": ("light_outline", COLOR_UNKNOWN),
}

#-------------------------------------------------------------------------------
# Page
#-------------------------------------------------------------------------------

def light(conditions, period, group):
    """The indicator light for one band group.

    When the conditions are out of date every light becomes an outline in its
    rating color.

    Args:
        conditions: Band conditions dict.
        period: "day" or "night".
        group: Band group key.

    Returns:
        A bitmap widget.
    """
    rating = conditions.get(period, {}).get(group, "unknown")
    icon, color = LIGHTS.get(rating, LIGHTS["unknown"])
    if conditions["stale"]:
        icon = "light_outline"
    return bitmap(icon, color)

def render_bands(conditions):
    """Render the band conditions page.

    Args:
        conditions: Band conditions dict, or None if there are none.

    Returns:
        A `render.Root` object.
    """
    if conditions == None:
        conditions = {"stale": True, "day": {}, "night": {}}

    children = [
        place(BAND_DAY_X + 1, 0, bitmap("sun", COLOR_SUN)),
        place(BAND_NIGHT_X + 1, 0, bitmap("moon", COLOR_MOON)),
    ]
    for row, (group, label) in enumerate(BAND_ROWS):
        y = BAND_FIRST_ROW_Y + row * BAND_ROW_HEIGHT
        children.append(place(BAND_LABEL_X, y - FONT_DIGIT_TOP, text(label)))
        children.append(place(BAND_DAY_X, y, light(conditions, "day", group)))
        children.append(place(BAND_NIGHT_X, y, light(conditions, "night", group)))

    return render.Root(child = render.Stack(children = children))
