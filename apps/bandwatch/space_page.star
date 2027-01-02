"""
Space weather page for BandWatch.

Line 1: SFI and K with trends. Line 2: NOAA R, S, and G scales. Line 3: X-ray
class and A with trend. Line 4: sunspot number with trend. Values from a
source that is out of date or unavailable are grey.

API:
    render_space_weather(wx): the page for a dict from `get_space_weather()`
"""

load("bitmaps.star", "bitmap", "bitmap_width")
load("display.star", "COLOR_FAIR", "COLOR_GOOD", "COLOR_LABEL", "COLOR_POOR", "COLOR_STALE", "COLOR_TEXT", "LABEL_GAP", "LINE_HEIGHT", "gap", "text")
load("render.star", "render")
load("swpc.star", "TREND_FLAT", "TREND_UP")

#-------------------------------------------------------------------------------
# Constants
#-------------------------------------------------------------------------------

# Each line is kept one pixel in from both edges. K and A are right-aligned,
# so they stay put when the values to their left change width (B1.4, X12, --)
# and a three-digit A still fits.
SPACE_MARGIN = 1

SCALE_GAP = 5  # pixels between the R, S, and G scales

#-------------------------------------------------------------------------------
# Helpers
#-------------------------------------------------------------------------------

def trend_arrow(direction, rising_is_good, stale = False):
    """A trend arrow, green when the change is good and red when it is bad.

    Args:
        direction: TREND_UP, TREND_DOWN, TREND_FLAT, or None.
        rising_is_good: True if a rising value is good for HF (SFI, SN),
            False if it is bad (K, A).
        stale: True to draw the arrow in grey because the data is out of date.

    Returns:
        A widget for the arrow, nudged down to sit in the middle of a text
        line, or an empty box of the same width if there is no trend so
        right-aligned values don't shift.
    """
    if direction == None:
        return gap(1 + bitmap_width("arrow_flat"))

    if direction == TREND_FLAT:
        icon = bitmap("arrow_flat", COLOR_STALE if stale else COLOR_LABEL)
    else:
        good = (direction == TREND_UP) == rising_is_good
        if stale:
            color = COLOR_STALE
        else:
            color = COLOR_GOOD if good else COLOR_POOR
        icon = bitmap("arrow_up" if direction == TREND_UP else "arrow_down", color)
    return render.Padding(pad = (1, 2, 0, 0), child = icon)

def labeled_value(label, value, arrow = None, stale = False):
    """A grey label, its value in white, and an optional trend arrow.

    Labels are grey and values white so letters and digits that look alike
    at this size (S and 5, B and 8, G and 6) are told apart by color. Values
    that are out of date or missing are drawn in a darker grey.

    Args:
        label: The label string.
        value: The value to show, or None for a missing value.
        arrow: Optional trend arrow widget.
        stale: True if the value is out of date.

    Returns:
        A `render.Row` object.
    """
    if value == None:
        stale = True
    children = [
        text(label, COLOR_LABEL),
        gap(LABEL_GAP),
        text(str(value) if value != None else "--", COLOR_STALE if stale else COLOR_TEXT),
    ]
    if arrow != None:
        children.append(arrow)
    return render.Row(children = children, cross_align = "start")

def scale_color(level, stale = False):
    """Color for a NOAA scale level.

    Args:
        level: Scale level 0-5, or None.
        stale: True if the level is out of date.

    Returns:
        Hex color: green for 0, amber for 1-2, red for 3 and above, or grey
        if the level is out of date or missing.
    """
    if level == None or stale:
        return COLOR_STALE
    if level == 0:
        return COLOR_GOOD
    if level <= 2:
        return COLOR_FAIR
    return COLOR_POOR

def line(number, left, right = None):
    """One text line of the page, with an optional item right-aligned.

    Args:
        number: Line number, 0 at the top.
        left: Widget at the left of the line.
        right: Optional widget at the right of the line.

    Returns:
        A `render.Padding` object holding the line.
    """
    children = [left]
    if right != None:
        children.append(right)
    return render.Padding(
        pad = (SPACE_MARGIN, number * LINE_HEIGHT, SPACE_MARGIN, 0),
        child = render.Row(
            children = children,
            expanded = True,
            main_align = "space_between",
            cross_align = "start",
        ),
    )

#-------------------------------------------------------------------------------
# Page
#-------------------------------------------------------------------------------

def render_space_weather(wx):
    """Render the space weather page.

    Args:
        wx: Dict of readings from `get_space_weather()`.

    Returns:
        A `render.Root` object.
    """
    scales = []
    for name in ("R", "S", "G"):
        level = wx[name.lower()]
        if len(scales) > 0:
            scales.append(gap(SCALE_GAP))
        scales.append(text(name, COLOR_LABEL))
        scales.append(text(
            str(level) if level != None else "-",
            scale_color(level, wx["stale_scales"]),
        ))

    children = [
        line(
            0,
            labeled_value(
                "SFI",
                wx["sfi"],
                trend_arrow(wx["sfi_trend"], True, wx["stale_daily"]),
                wx["stale_daily"],
            ),
            labeled_value(
                "K",
                wx["kp"],
                trend_arrow(wx["kp_trend"], False, wx["stale_kp"]),
                wx["stale_kp"],
            ),
        ),
        line(1, render.Row(children = scales)),
        line(
            2,
            labeled_value("XR", wx["xray"], stale = wx["stale_xray"]),
            labeled_value(
                "A",
                wx["a"],
                trend_arrow(wx["a_trend"], False, wx["stale_kp"]),
                wx["stale_kp"],
            ),
        ),
        line(
            3,
            labeled_value(
                "SN",
                wx["ssn"],
                trend_arrow(wx["ssn_trend"], True, wx["stale_daily"]),
                wx["stale_daily"],
            ),
        ),
    ]

    return render.Root(child = render.Stack(children = children))
