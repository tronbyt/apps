"""
Bitmap icons for BandWatch.

Each icon is a CSV file in the `icons` folder, one row of the file per row of
pixels, with 1 for a lit pixel and 0 for an unlit pixel. Every row of an icon
must have the same number of columns. The icons carry no color, so the same
shape can be drawn in any color, for example one indicator light for good,
fair, and poor ratings.

To add an icon, put its CSV file in `icons`, add a `load()` line for it below,
and add it to ICONS under the name the render code will use.

API:
    bitmap(name, color): widget for an icon drawn in a color
    bitmap_width(name): width of an icon in pixels
    bitmap_height(name): height of an icon in pixels
"""

load("encoding/csv.star", "csv")
load("icons/arrow_down.csv", ARROW_DOWN_CSV = "file")
load("icons/arrow_flat.csv", ARROW_FLAT_CSV = "file")
load("icons/arrow_up.csv", ARROW_UP_CSV = "file")
load("icons/light_outline.csv", LIGHT_OUTLINE_CSV = "file")
load("icons/light_rated.csv", LIGHT_RATED_CSV = "file")
load("icons/moon.csv", MOON_CSV = "file")
load("icons/sun.csv", SUN_CSV = "file")
load("render.star", "render")

#-------------------------------------------------------------------------------
# Loading
#-------------------------------------------------------------------------------

def read_bitmap(csv_file):
    """Read an icon from a CSV file.

    Args:
        csv_file: A file loaded with `load("icons/NAME.csv", NAME_CSV = "file")`.

    Returns:
        List of rows, each a list of "0" and "1" strings.
    """
    rows = csv.read_all(csv_file.readall())
    if len(rows) == 0:
        fail("{} has no rows".format(csv_file.path))
    for row in rows:
        for cell in row:
            if cell not in ("0", "1"):
                fail("{} has a value other than 0 or 1: {}".format(csv_file.path, cell))
    return rows

# Icons are read once, when the library is loaded.
ICONS = {
    "arrow_down": read_bitmap(ARROW_DOWN_CSV),
    "arrow_flat": read_bitmap(ARROW_FLAT_CSV),
    "arrow_up": read_bitmap(ARROW_UP_CSV),
    "light_outline": read_bitmap(LIGHT_OUTLINE_CSV),
    "light_rated": read_bitmap(LIGHT_RATED_CSV),
    "moon": read_bitmap(MOON_CSV),
    "sun": read_bitmap(SUN_CSV),
}

#-------------------------------------------------------------------------------
# Drawing
#-------------------------------------------------------------------------------

def bitmap_width(name):
    """Width of an icon.

    Args:
        name: Icon name, a key of ICONS.

    Returns:
        Width in pixels.
    """
    return len(ICONS[name][0])

def bitmap_height(name):
    """Height of an icon.

    Args:
        name: Icon name, a key of ICONS.

    Returns:
        Height in pixels.
    """
    return len(ICONS[name])

def bitmap(name, color):
    """Draw an icon in a color.

    Each horizontal run of lit pixels becomes one `render.Box`, which keeps the
    number of widgets low compared with drawing pixel by pixel.

    Args:
        name: Icon name, a key of ICONS.
        color: Hex color for the lit pixels.

    Returns:
        A `render.Stack` exactly the size of the icon.
    """
    rows = ICONS[name]
    children = [render.Box(width = bitmap_width(name), height = bitmap_height(name))]
    for y, row in enumerate(rows):
        start = None

        # The extra "0" closes a run that reaches the right edge.
        for x, cell in enumerate(row + ["0"]):
            if cell == "1" and start == None:
                start = x
            elif cell != "1" and start != None:
                children.append(
                    render.Padding(
                        pad = (start, y, 0, 0),
                        child = render.Box(width = x - start, height = 1, color = color),
                    ),
                )
                start = None
    return render.Stack(children = children)
