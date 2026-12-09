"""
Shared look for the BandWatch pages: font, colors, and small layout helpers.

API:
    FONT, LINE_HEIGHT, LABEL_GAP: text settings
    COLOR_*: the app's colors
    text(content, color): text in the app font
    gap(width): empty horizontal space
    place(x, y, child): a widget at an absolute screen position
"""

load("render.star", "render")

#-------------------------------------------------------------------------------
# Constants
#-------------------------------------------------------------------------------

FONT = "tb-8"
LINE_HEIGHT = 8
LABEL_GAP = 3  # pixels between a grey label and its value

COLOR_TEXT = "#ffffff"
COLOR_LABEL = "#969696"
COLOR_GOOD = "#00d23c"
COLOR_FAIR = "#ffb000"
COLOR_POOR = "#e61e1e"
COLOR_UNKNOWN = "#505050"
COLOR_STALE = "#6e6e6e"  # values that are out of date or unavailable
COLOR_SUN = "#ffc800"
COLOR_MOON = "#aaaaff"

#-------------------------------------------------------------------------------
# Helpers
#-------------------------------------------------------------------------------

def text(content, color = COLOR_TEXT):
    """Text in the app font.

    Args:
        content: The string to show.
        color: Hex color for the text.

    Returns:
        A `render.Text` object.
    """
    return render.Text(content = content, font = FONT, color = color)

def gap(width):
    """Empty horizontal space.

    Args:
        width: Width in pixels.

    Returns:
        A transparent `render.Box`.
    """
    return render.Box(width = width, height = 1)

def place(x, y, child):
    """Position a widget at an absolute screen location.

    Args:
        x: Tronbyt display x position [0...63]
        y: Tronbyt display y position [0...31]
        child: The widget to place.

    Returns:
        A `render.Padding` object for the location.
    """
    return render.Padding(pad = (x, y, 0, 0), child = child)
