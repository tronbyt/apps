"""
Applet: Rope Drop News
Summary: Your favorite theme park info
Description: View wait times and ride status for your favorite theme parks.
Author: Bennett Schoonerman
"""

load("http.star", "http")
load("render.star", "canvas", "render")
load("schema.star", "schema")

BASE_URL = "https://ropedropnews.com"
CACHE_TIME_SECONDS = 300  # 5 minutes
DEFAULT_PARK = "magic-kingdom"

PARKS = [
    schema.Option(display = "Magic Kingdom", value = "magic-kingdom"),
    schema.Option(display = "EPCOT", value = "epcot"),
    schema.Option(display = "Hollywood Studios", value = "hollywood-studios"),
    schema.Option(display = "Animal Kingdom", value = "animal-kingdom"),
    schema.Option(display = "Disneyland", value = "disneyland"),
    schema.Option(display = "California Adventure", value = "california-adventure"),
    schema.Option(display = "Epic Universe", value = "epic-universe"),
    schema.Option(display = "Universal Studios Florida", value = "universal-studios-florida"),
    schema.Option(display = "Islands of Adventure", value = "islands-of-adventure"),
    schema.Option(display = "Dollywood", value = "dollywood"),
    schema.Option(display = "Cedar Point", value = "cedar-point"),
    schema.Option(display = "Kings Island", value = "kings-island"),
]

GREEN = "#59D86C"
YELLOW = "#FFD447"
RED = "#FF5A5A"
GRAY = "#A0A0A0"
WHITE = "#FFFFFF"

def main(config):
    park_slug = config.str("park", DEFAULT_PARK)
    width, height = canvas.size()
    scale = 2 if canvas.is2x() else 1
    font = "terminus-16" if canvas.is2x() else "tom-thumb"

    url = BASE_URL + "/parks/" + park_slug + "/live"
    res = http.get(url, ttl_seconds = CACHE_TIME_SECONDS, headers = {"User-Agent": "RopeDropNewsApplet/1.0"})
    if res.status_code != 200:
        return render.Root(
            child = render.Column(
                main_align = "center",
                cross_align = "center",
                children = [
                    render.Text("Rope Drop News", font = font),
                    render.WrappedText(content = "Park data unavailable", font = font, color = RED, width = width),
                ],
            ),
        )

    data = res.json()
    park_name = data.get("name", "Theme Park")
    rides = data.get("rides", [])

    park_name_width = len(park_name) * (8 if canvas.is2x() else 4)
    header_text = render.Text(park_name, font = font, color = WHITE)
    header_content = render.Row(
        expanded = True,
        main_align = "center",
        cross_align = "center",
        children = [header_text],
    ) if park_name_width <= width else render.Marquee(
        width = width,
        child = header_text,
        scroll_direction = "horizontal",
    )

    header_height = 8 * scale

    # Top title
    header = render.Box(
        width = width,
        height = header_height,
        color = "#2e2e2e",
        child = header_content,
    )

    body_height = height - (7 * scale)

    if not data.get("isOpen", False):
        if config.bool("disable_when_park_closed", False):
            return []

        return render.Root(
            child = render.Column(
                children = [
                    header,
                    render.Box(
                        width = width,
                        height = body_height,
                        child = render.Row(
                            expanded = True,
                            main_align = "center",
                            cross_align = "center",
                            children = [
                                render.Emoji("⛔️", height = 20 if canvas.is2x() else 10),
                                render.Text(" Closed ", font = "10x20" if canvas.is2x() else "tb-8", color = RED),
                                render.Emoji("⛔️", height = 20 if canvas.is2x() else 10),
                            ],
                        ),
                    ),
                ],
            ),
        )

    bottom_height = 7 * scale
    ride_slides = []

    for ride in rides:
        status = ride.get("status", "")
        name = ride.get("name", "Unknown ride")
        wait = ride.get("wait")
        lightning_lane = ride.get("lightningLane")

        if status == "OPERATING":
            status_text = "OPEN"
            status_color = GREEN
            if wait == None:
                wait_text = "--"
                wait_color = GRAY
            else:
                wait_text = str(int(wait)) + "m" if wait == int(wait) else str(wait) + "m"
                if wait <= 15:
                    wait_color = GREEN
                elif wait <= 45:
                    wait_color = YELLOW
                else:
                    wait_color = RED
        else:
            status_text = status if status != "" else "CLOSED"
            wait_text = ""
            status_color = RED
            wait_color = RED

        detail_children = [render.Text(status_text, font = font, color = status_color)]
        if lightning_lane != None:
            detail_children.append(render.Text(lightning_lane, font = font, color = "#69A8FF"))
        if wait_text != "":
            detail_children.append(render.Text(wait_text, font = font, color = wait_color))

        name_height = body_height - bottom_height
        char_width = 8 if canvas.is2x() else 4
        name_width = len(name) * char_width
        name_lines = (name_width + width) // width
        name_text_height = name_lines * 8

        name_content = render.Box(
            width = width,
            height = name_height,
            child = render.Column(
                main_align = "center",
                cross_align = "center",
                children = [
                    render.WrappedText(content = name, font = font, width = width, align = "center", color = WHITE),
                ],
            ),
        )

        if name_text_height > name_height:
            name_content = render.Marquee(
                width = width,
                height = name_height,
                scroll_direction = "vertical",
                child = render.WrappedText(content = name, font = font, width = width, align = "center", color = WHITE),
            )

        bottom_row = render.Box(
            width = width,
            height = bottom_height,
            child = render.Row(
                expanded = True,
                main_align = "space_between",
                cross_align = "center",
                children = detail_children,
            ),
        )

        ride_slides.append(
            render.Box(
                width = width,
                height = body_height,
                child = render.Column(
                    children = [name_content, bottom_row],
                ),
            ),
        )

    if len(ride_slides) == 0:
        ride_slides.append(
            render.Box(
                color = "#42a421",
                width = width,
                height = body_height,
                child = render.Column(
                    main_align = "center",
                    cross_align = "center",
                    children = [render.Text("No live ride data", font = font, color = GRAY)],
                ),
            ),
        )

    slide_frames = []
    fade_levels = ["20", "40", "60", "80", "A0", "FF"]
    hold_frames = 25

    for slide_index in range(len(ride_slides)):
        for _ in range(hold_frames):
            slide_frames.append(ride_slides[slide_index])

        if slide_index < len(ride_slides) - 1:
            for alpha in fade_levels:
                slide_frames.append(
                    render.Stack(
                        children = [
                            ride_slides[slide_index],
                            render.Box(width = width, height = body_height, color = "#000000" + alpha),
                        ],
                    ),
                )

            fade_levels_reverse = ["FF", "A0", "80", "60", "40", "20"]
            for alpha in fade_levels_reverse:
                slide_frames.append(
                    render.Stack(
                        children = [
                            ride_slides[slide_index + 1],
                            render.Box(width = width, height = body_height, color = "#000000" + alpha),
                        ],
                    ),
                )

    speed = config.str("speed", "100")
    frame_delay = int(speed)

    return render.Root(
        delay = frame_delay,
        show_full_animation = True,
        child = render.Column(
            children = [
                header,
                render.Animation(children = slide_frames),
            ],
        ),
    )

def get_schema():
    return schema.Schema(
        version = "1",
        fields = [
            schema.Dropdown(
                id = "park",
                name = "Park",
                desc = "Choose the theme park to show.",
                icon = "locationDot",
                default = DEFAULT_PARK,
                options = PARKS,
            ),
            schema.Dropdown(
                id = "speed",
                name = "Speed",
                desc = "Choose the speed for each ride slide.",
                icon = "gaugeHigh",
                default = "100",
                options = [
                    schema.Option(display = "Fast", value = "50"),
                    schema.Option(display = "Medium", value = "100"),
                    schema.Option(display = "Slow", value = "150"),
                ],
            ),
            schema.Toggle(
                id = "disable_when_park_closed",
                name = "Disable When Park is Closed",
                desc = "Disable rendering when the park is closed",
                icon = "circleCheck",
                default = True,
            ),
        ],
    )
