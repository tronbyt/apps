"""
Applet: Tronbyt Firmware Updates
Summary: Device firmware updates
Description: Shows when new firmware is available for your Tronbyt device, comparing the version it's running with the newest firmware your Tronbyt server has for it.
Author: saltedlolly
"""

load("device.star", "device")
load("images/chip.png", CHIP_ICON = "file")
load("images/chip@2x.png", CHIP_ICON_2X = "file")
load("re.star", "re")
load("render.star", "canvas", "render")
load("schema.star", "schema")

CYAN = "#50d2e6"
GREEN = "#3cdc5a"
RED = "#ff5050"
WHITE = "#ffffff"
MUTED = "#999999"

def version_numbers(version):
    """[1, 7, 5] for "v1.7.5" or "1.7.5-dirty", or None if it isn't a version."""
    found = re.match(r"^v?(\d+)\.(\d+)\.(\d+)", version or "")
    if not found:
        return None
    return [int(n) for n in found[0][1:4]]

def short_version(version):
    """ "v1.7.5" for "v1.7.5-3-gabc123-dirty", so it fits on the display."""
    numbers = version_numbers(version)
    return "v%d.%d.%d" % (numbers[0], numbers[1], numbers[2]) if numbers else version

def logo(scale):
    return render.Image(src = (CHIP_ICON_2X if scale == 2 else CHIP_ICON).readall())

def centred(width, scale, children):
    """The chip icon above some lines, in the middle of the display. At 64x32 the gap below the icon is 1 pixel, so
    three lines fit under the 9-pixel icon."""
    return render.Box(
        width = width,
        height = canvas.height(),
        child = render.Column(
            cross_align = "center",
            children = [logo(scale), render.Box(width = 1, height = 4 if scale == 2 else 1)] + children,
        ),
    )

def fitting_text(options, font, width, color):
    """The first of options that fits in width with a pixel spare on each side, e.g. "Tronbyt Firmware" where
    there's room, otherwise "Firmware"."""
    for text in options[:-1]:
        label = render.Text(text, font = font, color = color)
        if label.size()[0] <= width - 2:
            return label
    return render.Text(options[-1], font = font, color = color)

def render_update(current, latest, width, scale, fonts):
    return centred(width, scale, [
        render.Text("UPDATE", font = fonts["title"], color = CYAN),
        render.Box(width = 1, height = scale),
        render.Row(
            children = [
                render.Text(short_version(current), font = fonts["small"], color = MUTED),
                render.Text(" > ", font = fonts["small"], color = MUTED),
                render.Text(short_version(latest), font = fonts["small"], color = WHITE),
            ],
        ),
        render.Box(width = 1, height = scale),
        fitting_text(["Tronbyt Firmware", "Firmware"], fonts["small"], width, MUTED),
    ])

def render_up_to_date(current, width, scale, fonts):
    return centred(width, scale, [
        render.Text("UP TO DATE", font = fonts["title"], color = GREEN),
        render.Box(width = 1, height = scale),
        fitting_text(["Tronbyt Firmware " + short_version(current), "Firmware " + short_version(current)], fonts["small"], width, MUTED),
    ])

def render_message(text, width, scale, fonts):
    return centred(width, scale, [render.WrappedText(text, font = fonts["small"], color = RED, width = width - 2, align = "center")])

def main(config):
    width, height = canvas.size()
    scale = 2 if canvas.is2x() else 1
    fonts = {
        "title": "terminus-16" if scale == 2 else "tb-8",
        "small": "tb-8" if scale == 2 else "tom-thumb",
    }
    only_when_update = config.bool("only_when_update", True)

    current = device.firmware_version()

    # Without a device (e.g. in `pixlet render` or a preview), show an example. A Tronbyt server always passes the
    # display's time zone as "$tz".
    if current == None and not config.get("$tz"):
        current, latest = "v1.7.0", "v1.7.5"
    elif not version_numbers(current):
        # The device hasn't reported its version yet, or it's a development build.
        if only_when_update:
            return []
        return render.Root(child = render.Box(width = width, height = height, child = render_message("Firmware version unknown", width, scale, fonts)))
    else:
        # The newest firmware the server has for this device: what its Firmware page would install. The server
        # checks GitHub for new releases itself, every 12 hours.
        latest = device.latest_firmware_version()
        if not version_numbers(latest):
            # The server has no firmware for this device.
            if only_when_update:
                return []
            return render.Root(child = render.Box(width = width, height = height, child = render_message("No firmware available on server", width, scale, fonts)))

    if version_numbers(latest) > version_numbers(current):
        child = render_update(current, latest, width, scale, fonts)
    elif only_when_update:
        return []
    else:
        child = render_up_to_date(current, width, scale, fonts)

    return render.Root(child = render.Box(width = width, height = height, child = child))

def get_schema():
    return schema.Schema(
        version = "1",
        fields = [
            schema.Toggle(
                id = "only_when_update",
                name = "Only show when there's an update",
                desc = "Turn off to also show when your device is up to date, so you can see it's working",
                icon = "eyeSlash",
                default = True,
            ),
        ],
    )
