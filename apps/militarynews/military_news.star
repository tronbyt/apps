"""
Applet: Military News
Summary: Display Military News
Description: Displays Military News from Military.com.
Author: Robert Ison
"""

load("http.star", "http")  #HTTP Client
load("render.star", "canvas", "render")
load("schema.star", "schema")
load("time.star", "time")
load("xpath.star", "xpath")  #XPath Expressions to read XML RSS Feed

CACHE_TTL_SECONDS = 86400  #1 Day

IS_2X = canvas.is2x()
SCALE = 2 if IS_2X else 1

LINE_HEIGHT = 8 * SCALE
MARQUEE_WIDTH = 64 * SCALE
HEADER_OFFSET = 15 * SCALE

# CHAR_WIDTH is FONT's (approximate) character width, used to offset the
# start of each marquee.
FONT = "terminus-16" if IS_2X else "5x8"
CHAR_WIDTH = 8 if IS_2X else 5
INSTRUCTIONS_FONT = "terminus-16" if IS_2X else "tb-8"

# render.Text clips at 1000px, which a long line in a 2x font passes, so on 2x
# a line is drawn as a row of TEXT_CHUNK-character pieces.
TEXT_CHUNK = 50

BRANCH_OPTIONS = [
    schema.Option(value = "air-force", display = "Air Force"),
    schema.Option(value = "army", display = "Army"),
    schema.Option(value = "coast-guard", display = "Coast Guard"),
    schema.Option(value = "marine-corps", display = "Marines"),
    schema.Option(value = "navy", display = "Navy"),
    schema.Option(value = "space-force", display = "Space Force"),
    schema.Option(display = "All Branches", value = "military"),
]

SCROLL_SPEED_OPTIONS = [
    schema.Option(
        display = "Slow Scroll",
        value = "60",
    ),
    schema.Option(
        display = "Medium Scroll",
        value = "45",
    ),
    schema.Option(
        display = "Fast Scroll",
        value = "30",
    ),
]

BRANCHES = [
    "air-force",
    "army",
    "coast-guard",
    "marine-corps",
    "navy",
    "space-force",
    "military",
]

BRANCH_COLOR_PALETTE = [
    # air-force
    ["#003594", "#B2B4B2", "#FFFFFF", "#FFC72C", "#FFC72C"],

    # army
    ["#FFCC01", "#F1E4C7", "#FFFFFF", "#7A8B6F", "#FFCC01"],

    # coast-guard
    ["#005DAA", "#FFFFFF", "#E6382F", "#9FD8FF", "#FFFFFF"],

    # marine-corps
    ["#CC101F", "#FFD500", "#FFFFFF", "#A77C29", "#FFD500"],

    # navy
    ["#E8B00F", "#C6CCD0", "#FFFFFF", "#088199", "#E8B00F"],

    # space-force
    ["#FFFFFF", "#C0C7D1", "#7FB3FF", "#8A8D8F", "#FFFFFF"],
]

BRANCH_FILTERS = {
    "air-force": [
        "air force topics",
        "air force bases",
        "air force",
        "airman",
        "airmen",
        "aircraft",
        "fighter aircraft",
        "attack aircraft",
        "surveillance aircraft",
        "unmanned aircraft systems",
    ],
    "army": [
        "><![cdata[army]]>",
        "army",
        "army rangers",
        "army training",
        "soldier",
        "soldiers",
        "west point",
    ],
    "coast-guard": [
        "coast guard",
        "uscg",
    ],
    "marine-corps": [
        "marine corps topics",
        "marine corps",
        "marine corps operations",
        "marine corps uniforms",
        "marine corps reserve",
        "marines",
    ],
    "navy": [
        "us navy topics",
        "navy",
        "sailor",
        "sailors",
        "fleet",
    ],
    "space-force": [
        "space force",
        "ussf",
        "guardian",
        "guardians",
    ],
}

def is_square():
    """True on a 64x64 panel.

    Panels are told apart by SHAPE, never by size: the 128x64 wide panel is
    also 64 tall.
    """
    w, h = canvas.size()
    return h == w

# A header line and HEADLINES headlines, each a LINE_HEIGHT marquee: three on
# a 64x32 panel, seven on a 64x64 one.
HEADLINES = (canvas.height() - LINE_HEIGHT) // LINE_HEIGHT

def main(config):
    selected_branch = config.get("branch", BRANCH_OPTIONS[6].value)
    branch_index = BRANCHES.index(selected_branch)

    if selected_branch == "military":
        palette_index = randomize(0, len(BRANCHES) - 2)
        header = "All Branches"
    else:
        palette_index = branch_index
        header = BRANCH_OPTIONS[branch_index].display

    show_instructions = config.bool("instructions", False)
    if show_instructions:
        return show_instructions_screen(BRANCH_COLOR_PALETTE[palette_index], int(config.get("scroll", 45)))

    colors = BRANCH_COLOR_PALETTE[palette_index]
    rss_feed_url = "https://www.military.com/feed/daily-news/?viewMode=syndicationYahoo&articleCount=15"

    xml_data = get_military_news(rss_feed_url)
    if xml_data == None:
        return []

    number_of_items = xml_data.count("<item>")
    if number_of_items == 0:
        return []

    doc = xpath.loads(xml_data)

    item_blocks = xml_data.split("<item>")
    matching_items = []
    nonmatching_items = []

    for item_num in range(1, number_of_items + 1):
        raw_item = ""
        if item_num < len(item_blocks):
            raw_item = item_blocks[item_num].split("</item>")[0].lower()

        matched = False

        if selected_branch == "military":
            matched = True
        else:
            for keyword in BRANCH_FILTERS.get(selected_branch, []):
                if raw_item.find(keyword) >= 0:
                    matched = True
                    break

        if matched:
            matching_items.append(item_num)
        else:
            nonmatching_items.append(item_num)

    selected_items = []

    if selected_branch == "military":
        pool = matching_items[:]
        for _ in range(HEADLINES):
            if len(pool) == 0:
                break
            pick_index = randomize(0, len(pool) - 1)
            selected_items.append(pool[pick_index])
            pool.pop(pick_index)
    elif len(matching_items) >= HEADLINES:
        pool = matching_items[:]
        for _ in range(HEADLINES):
            if len(pool) == 0:
                break
            pick_index = randomize(0, len(pool) - 1)
            selected_items.append(pool[pick_index])
            pool.pop(pick_index)
    else:
        for item_num in matching_items:
            selected_items.append(item_num)

        pool = nonmatching_items[:]
        remaining_slots = HEADLINES - len(selected_items)
        for _ in range(remaining_slots):
            if len(pool) == 0:
                break
            pick_index = randomize(0, len(pool) - 1)
            selected_items.append(pool[pick_index])
            pool.pop(pick_index)

    display_text_lines = []
    for item_num in selected_items:
        title = doc.query("//item[" + str(item_num) + "]/title") or ""
        display_text_lines.append(title)

    for _ in range(HEADLINES - len(display_text_lines)):
        display_text_lines.append("")

    # Each headline starts scrolling when the one above it has finished: the
    # header's width offsets the first, and every line after that waits for
    # all the headlines above it. The animation is therefore as long as all
    # the headlines laid end to end, and with seven of them that is more than
    # a Raspberry Pi can render inside the server's deadline -- so on a
    # square panel every headline starts with the first, and the animation
    # is only as long as the longest one. A 2x canvas does the same: its
    # wider text would take chained headlines past pixlet's frame limit.
    chain = not is_square() and not IS_2X
    lines = [
        render.Marquee(
            width = MARQUEE_WIDTH,
            offset_start = HEADER_OFFSET,
            child = render.Text(header, color = colors[4], font = FONT),
        ),
    ]
    chars_above = 0
    for i in range(HEADLINES):
        offset = len(header) * CHAR_WIDTH if (i == 0 or not chain) else chars_above * CHAR_WIDTH
        lines.append(render.Marquee(
            width = MARQUEE_WIDTH,
            offset_start = offset,
            child = long_text(display_text_lines[i], colors[i % 4], FONT),
        ))
        chars_above += len(display_text_lines[i])

    return render.Root(
        render.Column(
            children = lines,
        ),
        show_full_animation = True,
        delay = int(config.get("scroll", 45)),
    )

def get_military_news(rss):
    res = http.get(
        url = rss,
        headers = {
            "User-Agent": "curl/8.0",
            "Accept": "application/rss+xml, application/xml, text/xml, */*",
        },
        ttl_seconds = CACHE_TTL_SECONDS,
    )

    if res.status_code == 200:
        return res.body()
    else:
        return None

def show_instructions_screen(colors, delay):
    ##############################################################################################################################################################################################################################
    header = "Military News"
    instructions_1 = "Military.com hosts RSS feeds on Military specific news items from around the country. You select the branch of interest, or pick 'All Branches' to get news across all branches."
    instructions_2 = "The color display is based on the color palette of the branch of the news being presented. 3 random headlines will be presented at a time."
    instructions_3 = "To get more information on the artice titles presented, go to Military.com. "

    # On a 2x canvas the lines start together, as the headlines do (see main).
    return render.Root(
        render.Column(
            children = [
                render.Marquee(
                    width = MARQUEE_WIDTH,
                    offset_start = HEADER_OFFSET,
                    child = render.Text(header, color = colors[4], font = FONT),
                ),
                render.Marquee(
                    width = MARQUEE_WIDTH,
                    offset_start = len(header) * CHAR_WIDTH,
                    child = long_text(instructions_1, colors[0], INSTRUCTIONS_FONT),
                ),
                render.Marquee(
                    offset_start = len(header) * CHAR_WIDTH if IS_2X else len(instructions_1) * CHAR_WIDTH,
                    width = MARQUEE_WIDTH,
                    child = long_text(instructions_2, colors[1], INSTRUCTIONS_FONT),
                ),
                render.Marquee(
                    offset_start = len(header) * CHAR_WIDTH if IS_2X else (len(instructions_2) + len(instructions_1)) * CHAR_WIDTH,
                    width = MARQUEE_WIDTH,
                    child = long_text(instructions_3, colors[2], INSTRUCTIONS_FONT),
                ),
            ],
        ),
        show_full_animation = True,
        delay = delay,
    )

def long_text(content, color, font):
    if not IS_2X:
        return render.Text(content, color = color, font = font)
    return render.Row(
        children = [
            render.Text(content[i:i + TEXT_CHUNK], color = color, font = font)
            for i in range(0, len(content), TEXT_CHUNK)
        ],
    )

def randomize(min, max):
    now = time.now()
    rand = int(str(now.nanosecond)[-6:-3]) / 1000
    return int(rand * (max + 1 - min) + min)

def get_schema():
    return schema.Schema(
        version = "1",
        fields = [
            schema.Toggle(
                id = "instructions",
                name = "Show Instructions",
                desc = "",
                icon = "book",
                default = False,
            ),
            schema.Dropdown(
                id = "branch",
                name = "Branch",
                desc = "Military Branch",
                icon = "globe",
                options = BRANCH_OPTIONS,
                default = BRANCH_OPTIONS[0].value,
            ),
            schema.Dropdown(
                id = "scroll",
                name = "Scroll",
                desc = "Scroll Speed",
                icon = "stopwatch",
                options = SCROLL_SPEED_OPTIONS,
                default = SCROLL_SPEED_OPTIONS[0].value,
            ),
        ],
    )
