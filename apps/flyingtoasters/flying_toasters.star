"""
Applet: Flying Toasters
Summary: Classic After Dark toasters
Description: Winged chrome toasters and golden toast gliding across your display, featuring classic color and 1-bit B&W styles, toast darkness, and optional twinkling stars.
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
load("render.star", "render")
load("schema.star", "schema")

COLOR_TOASTERS = [
    SPRITE_00_ASSET.readall(),
    SPRITE_01_ASSET.readall(),
    SPRITE_02_ASSET.readall(),
    SPRITE_03_ASSET.readall(),
]

COLOR_TOAST_LIGHT = SPRITE_04_ASSET.readall()
COLOR_TOAST_DARK = SPRITE_05_ASSET.readall()
COLOR_TOAST_W = 17
COLOR_TOAST_H = 13

BW_TOASTERS = [
    SPRITE_06_ASSET.readall(),
    SPRITE_07_ASSET.readall(),
    SPRITE_08_ASSET.readall(),
    SPRITE_09_ASSET.readall(),
]

BW_TOAST = SPRITE_10_ASSET.readall()
BW_TOAST_W = 19
BW_TOAST_H = 14

WING_CYCLE = [0, 1, 2, 3, 2, 1]

STARS = [
    (6, 5, 0),
    (22, 3, 2),
    (41, 7, 4),
    (58, 4, 1),
    (12, 24, 3),
    (31, 17, 5),
    (50, 26, 2),
    (3, 15, 4),
    (60, 19, 0),
]

# Spaced across the 120x60 seamless wrap torus (dx=-1, dy=+0.5)
# so toasters glide along their native 2:1 isometric axis with zero collisions or edge pop-in.
TOASTERS = [
    (12, 8, 0),
    (36, 38, 2),
    (60, 14, 4),
    (84, 44, 1),
    (108, 24, 3),
]

TOASTS = [
    (24, 24, False),
    (52, 52, True),
    (74, 28, False),
    (102, 54, True),
]

NUM_FRAMES = 60
X_WRAP = 120
Y_WRAP = 60

def place(x, y, child):
    return render.Padding(
        pad = (x, y, 0, 0),
        child = child,
    )

def main(config):
    style = config.get("style", "color")
    toast_mode = config.get("toast_mode", "mixed")
    show_stars = config.bool("show_stars", False)
    speed_ms = int(config.get("speed_ms", "100"))

    if style == "bw":
        toaster_sprites = BW_TOASTERS
        toast_light = BW_TOAST
        toast_dark = BW_TOAST
        toast_w = BW_TOAST_W
        toast_h = BW_TOAST_H
    else:
        toaster_sprites = COLOR_TOASTERS
        toast_light = COLOR_TOAST_LIGHT
        toast_dark = COLOR_TOAST_DARK
        toast_w = COLOR_TOAST_W
        toast_h = COLOR_TOAST_H

    frames = []
    for f in range(NUM_FRAMES):
        layers = [
            render.Box(width = 64, height = 32, color = "#000000"),
        ]

        if show_stars:
            for sx, sy, sphase in STARS:
                bright = ((f // 5) + sphase) % 6 == 0
                layers.append(
                    place(
                        sx,
                        sy,
                        render.Box(
                            width = 1,
                            height = 1,
                            color = "#475569" if bright else "#1E293B",
                        ),
                    ),
                )

        for tx0, ty0, is_dark in TOASTS:
            x = ((tx0 - (f * 2)) % X_WRAP) - toast_w
            y = ((ty0 + f) % Y_WRAP) - toast_h
            if x < 64 and y < 32:
                if toast_mode == "dark":
                    tsrc = toast_dark
                elif toast_mode == "light":
                    tsrc = toast_light
                else:
                    tsrc = toast_dark if is_dark else toast_light
                layers.append(
                    place(
                        x,
                        y,
                        render.Image(src = tsrc, width = toast_w, height = toast_h),
                    ),
                )

        for x0, y0, wphase in TOASTERS:
            x = ((x0 - (f * 2)) % X_WRAP) - 22
            y = ((y0 + f) % Y_WRAP) - 22
            if x < 64 and y < 32:
                wing_idx = WING_CYCLE[(f + wphase) % 6]
                layers.append(
                    place(
                        x,
                        y,
                        render.Image(src = toaster_sprites[wing_idx], width = 22, height = 22),
                    ),
                )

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
                id = "style",
                name = "Art Style",
                desc = "Original 1993 16-color or 1990 Classic Mac B&W sprites",
                icon = "palette",
                default = "color",
                options = [
                    schema.Option(display = "After Dark Color (1993)", value = "color"),
                    schema.Option(display = "Classic Mac B&W (1990)", value = "bw"),
                ],
            ),
            schema.Dropdown(
                id = "toast_mode",
                name = "Toast Darkness",
                desc = "How dark to toast the flying slices",
                icon = "fire",
                default = "mixed",
                options = [
                    schema.Option(display = "Mixed (Light & Dark)", value = "mixed"),
                    schema.Option(display = "Golden (Original)", value = "light"),
                    schema.Option(display = "Dark Toast", value = "dark"),
                ],
            ),
            schema.Toggle(
                id = "show_stars",
                name = "Twinkling Stars",
                desc = "Subtle starry background (off = authentic pure black)",
                icon = "star",
                default = False,
            ),
            schema.Dropdown(
                id = "speed_ms",
                name = "Flight Speed",
                desc = "Animation frame delay in milliseconds",
                icon = "gauge",
                default = "100",
                options = [
                    schema.Option(display = "Fast", value = "80"),
                    schema.Option(display = "Classic", value = "100"),
                    schema.Option(display = "Relaxed", value = "135"),
                ],
            ),
        ],
    )
