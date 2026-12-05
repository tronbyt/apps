"""
Applet: BandWatch
Summary: HF bands and space weather
Description: Display HF band conditions from N0NBH or current space weather from NOAA SWPC.
Author: Brian McLaughlin (SpinStabilized)
"""

# The app is split into libraries:
#   n0nbh.star       band conditions from N0NBH (the band conditions interface)
#   swpc.star        space weather from NOAA SWPC
#   bands_page.star  the band conditions page
#   space_page.star  the space weather page
#   display.star     font, colors, and layout helpers shared by the pages
#   bitmaps.star     icons, read from the CSV files in `icons`
#
# To use a different band conditions library, change the n0nbh.star load
# below to the new library. It must provide `get_band_conditions(config)` as
# described in n0nbh.star.

load("bands_page.star", "render_bands")
load("n0nbh.star", "get_band_conditions")
load("schema.star", "schema")
load("space_page.star", "render_space_weather")
load("swpc.star", "get_space_weather")

#-------------------------------------------------------------------------------
# Constants
#-------------------------------------------------------------------------------

# The following DEFAULT_ configurations are strings for compatibility with the
# `config` and `schema` libraries.
DEFAULT_PAGE = "bands"

#-------------------------------------------------------------------------------
# Main
#-------------------------------------------------------------------------------

def main(config):
    """Main function body.

    Args:
       config: A Tronbyt configuration object

    Returns:
        A `render.Root` object.
    """
    page = config.str("page", DEFAULT_PAGE)

    if page == "space":
        return render_space_weather(get_space_weather())
    return render_bands(get_band_conditions(config))

def get_schema():
    """Provide the schema for the Tronbyt app configuration.

    Returns:
        A `schema.Schema` object.
    """
    return schema.Schema(
        version = "1",
        fields = [
            schema.Dropdown(
                id = "page",
                name = "Page",
                desc = "Which page to show. Install the app twice to see both. " +
                       "Out-of-date values show as grey numbers or empty circles.",
                icon = "towerBroadcast",
                options = [
                    schema.Option(display = "Band Conditions", value = "bands"),
                    schema.Option(display = "Space Weather", value = "space"),
                ],
                default = DEFAULT_PAGE,
            ),
        ],
    )
