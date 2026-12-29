"""
Applet: Zany Hamburger
Summary: Zany Golf bouncing hamburger
Description: The iconic bouncing hamburger from Zany Golf Hole #2 (Hamburger Hole) springing open in mid-air over the cup while a golf ball sneaks in for a putt.
Author: kevin1024
"""

load("images/sprite_00.png", SPRITE_00_ASSET = "file")
load("images/sprite_01.png", SPRITE_01_ASSET = "file")
load("images/sprite_02.png", SPRITE_02_ASSET = "file")
load("images/sprite_03.png", SPRITE_03_ASSET = "file")
load("images/sprite_04.png", SPRITE_04_ASSET = "file")
load("images/sprite_05.png", SPRITE_05_ASSET = "file")
load("images/sprite_06.png", SPRITE_06_ASSET = "file")
load("images/sprite_07.png", SPRITE_07_ASSET = "file")
load("images/sprite_08.png", SPRITE_08_ASSET = "file")
load("images/sprite_09.png", SPRITE_09_ASSET = "file")
load("images/sprite_10.png", SPRITE_10_ASSET = "file")
load("images/sprite_11.png", SPRITE_11_ASSET = "file")
load("render.star", "render")
load("schema.star", "schema")

BG_GREEN = SPRITE_00_ASSET.readall()
BG_BLACK = SPRITE_01_ASSET.readall()
BALL = SPRITE_02_ASSET.readall()

# All 9 real 1988 Apple IIGS SPRITES8.SPR bouncing hamburger frames (closed -> fully expanded!)
BURGERS = [
    (SPRITE_03_ASSET.readall(), 20, 14),
    (SPRITE_04_ASSET.readall(), 20, 15),
    (SPRITE_05_ASSET.readall(), 20, 17),
    (SPRITE_06_ASSET.readall(), 20, 18),
    (SPRITE_07_ASSET.readall(), 20, 20),
    (SPRITE_08_ASSET.readall(), 20, 23),
    (SPRITE_09_ASSET.readall(), 20, 24),
    (SPRITE_10_ASSET.readall(), 20, 26),
    (SPRITE_11_ASSET.readall(), 20, 27),
]

# Authentic bounce sequences (sprite_idx, lift_px above resting hole at y_bottom=30):
# Bounce 1 (30 frames): Full high accordion bounce (0..8..0) lifting 5px off the hole so the red ball drops in!
BOUNCE_HIGH = [
    (0, 0),
    (0, 0),
    (0, 0),
    (1, 0),
    (2, 1),
    (3, 2),
    (4, 3),
    (5, 4),
    (6, 5),
    (7, 5),
    (8, 5),
    (8, 5),
    (7, 5),
    (6, 5),
    (5, 4),
    (4, 3),
    (3, 2),
    (2, 1),
    (1, 0),
    (0, 0),
    (0, 0),
    (0, 0),
    (0, 0),
    (0, 0),
    (0, 0),
    (0, 0),
    (0, 0),
    (0, 0),
    (0, 0),
    (0, 0),
]

# Bounce 2 (30 frames): Punchier medium bounce (0..6..0)
BOUNCE_MED = [
    (0, 0),
    (0, 0),
    (0, 0),
    (0, 0),
    (1, 0),
    (2, 1),
    (3, 2),
    (4, 3),
    (5, 4),
    (6, 4),
    (6, 4),
    (5, 4),
    (4, 3),
    (3, 2),
    (2, 1),
    (1, 0),
    (0, 0),
    (0, 0),
    (0, 0),
    (0, 0),
    (0, 0),
    (0, 0),
    (0, 0),
    (0, 0),
    (0, 0),
    (0, 0),
    (0, 0),
    (0, 0),
    (0, 0),
    (0, 0),
]

SCHEDULE = BOUNCE_HIGH + BOUNCE_MED
NUM_FRAMES = 60

def place(x, y, child):
    return render.Padding(
        pad = (x, y, 0, 0),
        child = child,
    )

def main(config):
    bg_style = config.get("bg_style", "green")
    show_ball = config.bool("show_ball", True)
    speed_ms = int(config.get("speed_ms", "75"))

    bg_src = BG_BLACK if bg_style == "black" else BG_GREEN

    frames = []
    for f in range(NUM_FRAMES):
        b_idx, lift = SCHEDULE[f]
        bsp, bw, bh = BURGERS[b_idx]

        # Bottom of resting burger covers the hole cleanly at y_bottom=30 (lifts up to y_bottom=25 at peak -> top y=-1 clamped to 0!)
        by = max(0, 30 - bh - lift)

        layers = [
            render.Image(src = bg_src, width = 64, height = 32),
        ]

        if bg_style == "green" and lift == 0:
            layers.append(place(23, 30, render.Box(width = 16, height = 1, color = "#103000")))

        # Little red golf ball rolling down the isometric green and dropping into the cup during Bounce 1!
        if show_ball:
            if f >= 1 and f <= 12:
                u = (f - 1) / 12.0
                bx = int(60 + (30 - 60) * u + 0.5)
                by_ball = int(13 + (26 - 13) * u + 0.5)
                layers.append(place(bx, by_ball, render.Image(src = BALL, width = 3, height = 3)))
            elif f == 13 or f == 14:
                layers.append(place(31, 26, render.Box(width = 1, height = 1, color = "#E0E0E0")))

        layers.append(place(22, by, render.Image(src = bsp, width = bw, height = bh)))

        frames.append(
            render.Box(
                width = 64,
                height = 32,
                color = "#000000",
                child = render.Stack(children = layers),
            ),
        )

    return render.Root(
        delay = speed_ms,
        child = render.Animation(children = frames),
    )

def get_schema():
    return schema.Schema(
        version = "1",
        fields = [
            schema.Dropdown(
                id = "bg_style",
                name = "Course Style",
                desc = "Classic Hole #2 putting green or pure black background",
                icon = "flag",
                default = "green",
                options = [
                    schema.Option(display = "Hole #2 Putting Green", value = "green"),
                    schema.Option(display = "Pure Black", value = "black"),
                ],
            ),
            schema.Toggle(
                id = "show_ball",
                name = "Rolling Golf Ball",
                desc = "Sink a putt underneath the bouncing hamburger",
                icon = "circle",
                default = True,
            ),
            schema.Dropdown(
                id = "speed_ms",
                name = "Bounce Speed",
                desc = "Animation frame delay in milliseconds",
                icon = "gauge",
                default = "75",
                options = [
                    schema.Option(display = "Fast (Clicking Frenzy)", value = "55"),
                    schema.Option(display = "Classic", value = "75"),
                    schema.Option(display = "Relaxed", value = "100"),
                ],
            ),
        ],
    )
