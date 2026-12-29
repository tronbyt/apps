"""
Applet: Xenocide
Summary: Classic Apple IIGS Xenocide
Description: Animated tribute to the 1989 Apple IIGS classic Xenocide: dripping-slime title intro, Level 1 hovercraft windshield bug splats, and Level 2 underground cave action.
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
load("images/sprite_12.png", SPRITE_12_ASSET = "file")
load("images/sprite_13.png", SPRITE_13_ASSET = "file")
load("images/sprite_14.png", SPRITE_14_ASSET = "file")
load("images/sprite_15.png", SPRITE_15_ASSET = "file")
load("images/sprite_16.png", SPRITE_16_ASSET = "file")
load("images/sprite_17.png", SPRITE_17_ASSET = "file")
load("images/sprite_18.png", SPRITE_18_ASSET = "file")
load("images/sprite_19.png", SPRITE_19_ASSET = "file")
load("images/sprite_20.png", SPRITE_20_ASSET = "file")
load("images/sprite_21.png", SPRITE_21_ASSET = "file")
load("images/sprite_22.png", SPRITE_22_ASSET = "file")
load("images/sprite_23.png", SPRITE_23_ASSET = "file")
load("images/sprite_24.png", SPRITE_24_ASSET = "file")
load("images/sprite_25.png", SPRITE_25_ASSET = "file")
load("images/sprite_26.png", SPRITE_26_ASSET = "file")
load("images/sprite_27.png", SPRITE_27_ASSET = "file")
load("images/sprite_28.png", SPRITE_28_ASSET = "file")
load("images/sprite_29.png", SPRITE_29_ASSET = "file")
load("images/sprite_30.png", SPRITE_30_ASSET = "file")
load("images/sprite_31.png", SPRITE_31_ASSET = "file")
load("images/sprite_32.png", SPRITE_32_ASSET = "file")
load("images/sprite_33.png", SPRITE_33_ASSET = "file")
load("images/sprite_34.png", SPRITE_34_ASSET = "file")
load("images/sprite_35.png", SPRITE_35_ASSET = "file")
load("images/sprite_36.png", SPRITE_36_ASSET = "file")
load("images/sprite_37.png", SPRITE_37_ASSET = "file")
load("images/sprite_38.png", SPRITE_38_ASSET = "file")
load("images/sprite_39.png", SPRITE_39_ASSET = "file")
load("images/sprite_40.png", SPRITE_40_ASSET = "file")
load("images/sprite_41.png", SPRITE_41_ASSET = "file")
load("images/sprite_42.png", SPRITE_42_ASSET = "file")
load("images/sprite_43.png", SPRITE_43_ASSET = "file")
load("images/sprite_44.png", SPRITE_44_ASSET = "file")
load("images/sprite_45.png", SPRITE_45_ASSET = "file")
load("images/sprite_46.png", SPRITE_46_ASSET = "file")
load("images/sprite_47.png", SPRITE_47_ASSET = "file")
load("math.star", "math")
load("render.star", "render")
load("schema.star", "schema")

ORBIT_BG = SPRITE_00_ASSET.readall()

TITLE_FRAMES = [
    SPRITE_01_ASSET.readall(),
    SPRITE_02_ASSET.readall(),
    SPRITE_03_ASSET.readall(),
    SPRITE_04_ASSET.readall(),
    SPRITE_05_ASSET.readall(),
    SPRITE_06_ASSET.readall(),
]

# Level 1 Hovercraft assets
COCKPIT = SPRITE_07_ASSET.readall()
MTN = SPRITE_08_ASSET.readall()
MTN_W, MTN_H = 18, 9

FLY_SM = (SPRITE_09_ASSET.readall(), 10, 8)
FLY_MD = (SPRITE_10_ASSET.readall(), 14, 11)
FLY_LG1 = (SPRITE_11_ASSET.readall(), 18, 15)
FLY_LG2 = (SPRITE_12_ASSET.readall(), 18, 14)

SQ_SM = (SPRITE_13_ASSET.readall(), 10, 6)
SQ_MD = (SPRITE_14_ASSET.readall(), 16, 9)
SQ_LG1 = (SPRITE_15_ASSET.readall(), 20, 13)
SQ_LG2 = (SPRITE_16_ASSET.readall(), 20, 12)

BASE_SM = (SPRITE_17_ASSET.readall(), 20, 8)
BASE_MD = (SPRITE_18_ASSET.readall(), 34, 13)
BASE_LG = (SPRITE_19_ASSET.readall(), 48, 19)

MATS = {
    "star": (SPRITE_20_ASSET.readall(), 16, 13),
    "blood": (SPRITE_21_ASSET.readall(), 18, 13),
    "yell": (SPRITE_22_ASSET.readall(), 15, 12),
    "mega": (SPRITE_23_ASSET.readall(), 21, 16),
    "guts": (SPRITE_24_ASSET.readall(), 21, 16),
    "eyes": (SPRITE_25_ASSET.readall(), 17, 12),
    "crack": (SPRITE_26_ASSET.readall(), 24, 11),
}

# Level 2 Underground Cave assets (SET.CAVE1 + CAVE3.PAK)
CAVE_BG = SPRITE_27_ASSET.readall()
CAVE_HUD = SPRITE_28_ASSET.readall()
HERO_1 = SPRITE_29_ASSET.readall()
HERO_2 = SPRITE_30_ASSET.readall()
EYE_1 = SPRITE_31_ASSET.readall()
EYE_2 = SPRITE_32_ASSET.readall()
BLOB_1 = SPRITE_33_ASSET.readall()
BLOB_2 = SPRITE_34_ASSET.readall()
MOTH_1 = SPRITE_35_ASSET.readall()
MOTH_2 = SPRITE_36_ASSET.readall()
BALL_RED = SPRITE_37_ASSET.readall()
BALL_HOT = SPRITE_38_ASSET.readall()
EXP_RING = [
    SPRITE_39_ASSET.readall(),
    SPRITE_40_ASSET.readall(),
    SPRITE_41_ASSET.readall(),
    SPRITE_42_ASSET.readall(),
    SPRITE_43_ASSET.readall(),
]
EXP_SPARK = [
    SPRITE_44_ASSET.readall(),
    SPRITE_45_ASSET.readall(),
    SPRITE_46_ASSET.readall(),
    SPRITE_47_ASSET.readall(),
]

# Level 1 Hovercraft waves (60 frames total: splats pile up with NO wiper, then dive into MC-109IA bunker!)
WAVES = [
    (1, 8, "fly", 34, 8, "star"),
    (9, 16, "squid", 2, 3, "eyes"),
    (17, 24, "fly", 33, 1, "blood"),
    (25, 32, "squid", 4, 10, "yell"),
    (33, 40, "fly", 14, 1, "mega"),
    (41, 47, "squid", 18, 6, "guts"),
    (45, 49, "fly", 16, 11, "crack"),
]

STARS = [
    (6, 2),
    (14, 5),
    (22, 1),
    (31, 3),
    (41, 2),
    (48, 6),
    (10, 8),
    (36, 7),
    (45, 3),
]

def place(x, y, child):
    return render.Padding(
        pad = (x, y, 0, 0),
        child = child,
    )

def render_title_frame(t):
    # t in 0..23: drop logo in (0..5), drip green slime (6..20), shutter into Level 1 (21..23)
    layers = [
        render.Image(src = ORBIT_BG, width = 64, height = 32),
    ]
    if t % 4 < 2:
        layers.append(place(48, 3, render.Box(width = 1, height = 1, color = "#FFFFFF")))
    if (t + 2) % 6 < 3:
        layers.append(place(17, 7, render.Box(width = 1, height = 1, color = "#FFFFFF")))

    if t < 5:
        ly = -10 + (t * 2)
        slime_idx = 0
    else:
        ly = 2
        slime_idx = min(5, (t - 5) // 3)

    layers.append(place(2, ly, render.Image(src = TITLE_FRAMES[slime_idx], width = 60, height = 11)))

    if t >= 21:
        sh = (t - 20) * 5
        layers.append(place(0, 0, render.Box(width = 64, height = sh, color = "#555555")))
        layers.append(place(0, 32 - sh, render.Box(width = 64, height = sh, color = "#555555")))

    return render.Box(
        width = 64,
        height = 32,
        color = "#000000",
        child = render.Stack(children = layers),
    )

def render_level1_frame(g):
    # g in 0..59: Moon 1 hovercraft windshield splats -> dive into MC-109IA bunker at g=51..59!
    sway = int(math.round(2.5 * math.sin(g * 0.16)))
    splat_now = False
    for w in WAVES:
        if g == w[1]:
            splat_now = True

    shake_y = 1 if splat_now else 0
    hy = 12 + shake_y

    vp_layers = [
        render.Box(width = 52, height = 23, color = "#000000"),
    ]

    for sx, sy in STARS:
        px = (sx - sway) % 52
        py = sy + shake_y
        if py >= 0 and py < hy:
            col = "#CCCCCC" if ((sx + (g // 5)) % 3 != 0) else "#FFFFFF"
            vp_layers.append(place(px, py, render.Box(width = 1, height = 1, color = col)))

    # Scrolling Moon 1 jagged mountain
    mtn_x = ((44 - (g // 2)) % 72) - MTN_W
    vp_layers.append(place(mtn_x, hy - MTN_H + 2, render.Image(src = MTN, width = MTN_W, height = MTN_H)))

    # Lunar surface
    vp_layers.append(place(0, hy, render.Box(width = 52, height = 2, color = "#888888")))
    vp_layers.append(place(0, hy + 2, render.Box(width = 52, height = 23 - (hy + 2), color = "#555555")))

    phase = (g * 2) % 10
    for depth in range(0, 23 - hy):
        if (depth - (phase // 2)) % 4 == 0:
            for k in range(-2, 3):
                gx = 26 + k * (6 + depth * 2) + sway
                if gx >= 1 and gx < 50:
                    vp_layers.append(place(gx, hy + depth, render.Box(width = 1, height = 1, color = "#222222")))
                    if depth >= 3:
                        vp_layers.append(place(gx + 1, hy + depth, render.Box(width = 1, height = 1, color = "#888888")))

    # MC-109IA Cave Entrance Bunker zooming in at the end of Level 1 (g=50..58)!
    if g >= 50 and g < 58:
        if g < 53:
            bsp, bw, bh = BASE_SM
            by = hy - bh + 2
        elif g < 56:
            bsp, bw, bh = BASE_MD
            by = hy - bh + 5
        else:
            bsp, bw, bh = BASE_LG
            by = hy - bh + 9
        vp_layers.append(place((52 - bw) // 2, by, render.Image(src = bsp, width = bw, height = bh)))

    # Active approaching Moon 1 aliens (real HOV.LEVEL1 mipmaps!)
    for start_g, splat_g, etype, tvx, tvy, _ in WAVES:
        if g >= start_g and g < splat_g:
            u = float(g - start_g) / float(splat_g - start_g)
            if etype == "fly":
                if u < 0.35:
                    esp, ew, eh = FLY_SM
                elif u < 0.70:
                    esp, ew, eh = FLY_MD
                else:
                    esp, ew, eh = FLY_LG1 if (g % 2 == 0) else FLY_LG2
            elif u < 0.35:
                esp, ew, eh = SQ_SM
            elif u < 0.70:
                esp, ew, eh = SQ_MD
            else:
                esp, ew, eh = SQ_LG1 if (g % 2 == 0) else SQ_LG2
            cx0 = 26.0 + (tvx - 26.0) * 0.45
            cx = int(math.round(cx0 + (tvx + 8 - cx0) * u))
            cy = int(math.round((hy - 1) + (tvy + 6 - (hy - 1)) * u))
            bx = cx - (ew // 2)
            by = cy - (eh // 2) + (1 if (etype == "fly" and g % 2 == 0) else 0)
            vp_layers.append(place(bx, by, render.Image(src = esp, width = ew, height = eh)))

    # Accumulated authentic MATS.bin windshield splats (NO WIPER - they stay stuck!)
    for _, splat_g, _, tvx, tvy, mkey in WAVES:
        if g >= splat_g:
            age = g - splat_g
            drip = 0 if mkey == "crack" else min(2, age // 20)
            msp, mw, mh = MATS[mkey]
            vp_layers.append(place(tvx, tvy + drip, render.Image(src = msp, width = mw, height = mh)))

    if splat_now:
        for _, splat_g, _, tvx, tvy, mkey in WAVES:
            if g == splat_g:
                _, mw, mh = MATS[mkey]
                vp_layers.append(place(tvx + (mw // 2), tvy + (mh // 2), render.Box(width = 2, height = 1, color = "#FFFFFF")))

    # Dive into the dark MC-109IA tunnel portal on frames 58..59 -> Level 2 Cave!
    if g >= 58:
        vp_layers.append(render.Box(width = 52, height = 23, color = "#000000"))

    alert = g >= 40
    blip_col = "#FF0000" if alert else "#00FF00"
    root_layers = [
        render.Box(width = 64, height = 32, color = "#000000"),
        place(
            6,
            3,
            render.Box(
                width = 52,
                height = 23,
                child = render.Stack(children = vp_layers),
            ),
        ),
        render.Image(src = COCKPIT, width = 64, height = 32),
        place(2 + (g % 2), 6 + ((g * 2) % 11), render.Box(width = 1, height = 1, color = blip_col)),
        place(60 + ((g + 1) % 2), 17 - ((g * 2) % 11), render.Box(width = 1, height = 1, color = blip_col)),
    ]

    if alert and (g % 4) < 2:
        root_layers.append(place(30, 1, render.Box(width = 2, height = 1, color = "#FF0000")))
        root_layers.append(place(33, 1, render.Box(width = 2, height = 1, color = "#FF0000")))

    return render.Box(
        width = 64,
        height = 32,
        color = "#000000",
        child = render.Stack(children = root_layers),
    )

def render_level2_frame(c):
    # c in 0..43: Level 2 Underground Cave side-scroller with real SET.CAVE1 sprites!
    scroll = (c * 2) % 128
    vp_layers = [
        render.Box(width = 60, height = 24, color = "#000000"),
        # Seamlessly wrapped scrolling 128x24 rocky cavern background (2 copies side-by-side)
        place(-scroll, 0, render.Image(src = CAVE_BG, width = 128, height = 24)),
        place(128 - scroll, 0, render.Image(src = CAVE_BG, width = 128, height = 24)),
    ]

    # Jetpack hero hovering smoothly through the open center cavern corridor!
    hy = 5 + (1 if ((c % 8) >= 4) else 0)
    hsp = HERO_1 if (c % 4 < 2) else HERO_2
    vp_layers.append(place(6, hy, render.Image(src = hsp, width = 10, height = 14)))

    # Rapid auto-blaster red/yellow laser bolts shooting right from hero's blaster!
    for lphase in (0, 5):
        lx = 16 + (((c * 5) + (lphase * 5)) % 38)
        ly = hy + 6
        vp_layers.append(place(lx, ly, render.Box(width = 4, height = 1, color = "#FF0000")))
        vp_layers.append(place(lx + 4, ly, render.Box(width = 1, height = 1, color = "#FFFF00")))

    # --- Wave A (c=0..14): Floating Eyeball Monster swoops in & gets blasted! ---
    if c < 10:
        ex = 56 - (c * 2)
        ey = 8 + int(math.round(2.0 * math.sin(c * 0.5)))
        esp = EYE_1 if (c % 4 < 2) else EYE_2
        vp_layers.append(place(ex, ey, render.Image(src = esp, width = 12, height = 6)))
    elif c < 15:
        vp_layers.append(place(36, 7, render.Image(src = EXP_RING[c - 10], width = 8, height = 8)))

    # --- Wave B (c=12..33): Exact 1:1 8x8 SET.CAVE1 Chain-Exploding Red-Nub Balls (tiles 66 & 69)! ---
    # Pyramid wall of 5 exact 8x8 balls at y=4 & y=12 (fits exact 16px cavern corridor!)
    # Each ball: (dx, dy, pop_frame, use_spark)
    if c >= 12 and c < 34:
        wx = 58 - ((c - 12) * 2)
        if wx < 34:
            wx = 34
        balls = [
            (0, 12, 20, True),
            (8, 12, 22, False),
            (4, 4, 23, True),
            (12, 4, 25, False),
            (16, 12, 26, True),
        ]
        for bx_off, by_pos, pop_f, use_spark in balls:
            bx = wx + bx_off
            if c < pop_f - 1:
                vp_layers.append(place(bx, by_pos, render.Image(src = BALL_RED, width = 8, height = 8)))
            elif c == pop_f - 1:
                # Flash exact tile 69 yellow-hot 1 frame before detonation!
                vp_layers.append(place(bx, by_pos, render.Image(src = BALL_HOT, width = 8, height = 8)))
            else:
                ef = c - pop_f
                if use_spark and ef < 4:
                    vp_layers.append(place(bx, by_pos, render.Image(src = EXP_SPARK[ef], width = 8, height = 8)))
                elif (not use_spark) and ef < 5:
                    vp_layers.append(place(bx, by_pos, render.Image(src = EXP_RING[ef], width = 8, height = 8)))

    # --- Wave C (c=31..43): Pulsing Neon-Green Alien Blob blasted with exact 8x8 ring explosion! ---
    if c >= 31 and c < 39:
        bx = 56 - ((c - 31) * 2)
        bsp = BLOB_1 if (c % 4 < 2) else BLOB_2
        vp_layers.append(place(bx, 7 + (c % 2), render.Image(src = bsp, width = 10, height = 10)))
    elif c >= 39:
        ef = c - 39
        if ef < 5:
            vp_layers.append(place(38, 7, render.Image(src = EXP_RING[ef], width = 8, height = 8)))
        if ef >= 1 and ef - 1 < 4:
            vp_layers.append(place(43, 11, render.Image(src = EXP_SPARK[ef - 1], width = 8, height = 8)))

    root_layers = [
        render.Box(width = 64, height = 32, color = "#000000"),
        place(
            2,
            3,
            render.Box(
                width = 60,
                height = 24,
                child = render.Stack(children = vp_layers),
            ),
        ),
        render.Image(src = CAVE_HUD, width = 64, height = 32),
    ]

    return render.Box(
        width = 64,
        height = 32,
        color = "#000000",
        child = render.Stack(children = root_layers),
    )

def main(config):
    mode = config.get("mode", "full")
    speed_ms = int(config.get("speed_ms", "85"))

    frames = []
    if mode == "title":
        for t in range(21):
            frames.append(render_title_frame(t))
        for _ in range(12):
            frames.append(render_title_frame(20))
    elif mode == "level1":
        for g in range(60):
            frames.append(render_level1_frame(g))
    elif mode == "level2":
        for c in range(44):
            frames.append(render_level2_frame(c))
    else:
        for t in range(24):
            frames.append(render_title_frame(t))
        for g in range(60):
            frames.append(render_level1_frame(g))
        for c in range(44):
            frames.append(render_level2_frame(c))

    return render.Root(
        delay = speed_ms,
        child = render.Animation(children = frames),
    )

def get_schema():
    return schema.Schema(
        version = "1",
        fields = [
            schema.Dropdown(
                id = "mode",
                name = "Sequence Mode",
                desc = "Play the full Title + Level 1 + Level 2 showcase, or a single act",
                icon = "film",
                default = "full",
                options = [
                    schema.Option(display = "Full Demo (Title + Lvl 1 + Lvl 2)", value = "full"),
                    schema.Option(display = "Level 1 Hovercraft Only", value = "level1"),
                    schema.Option(display = "Level 2 Underground Cave Only", value = "level2"),
                    schema.Option(display = "Title Sequence Only", value = "title"),
                ],
            ),
            schema.Dropdown(
                id = "speed_ms",
                name = "Playback Speed",
                desc = "Animation frame delay in milliseconds",
                icon = "gauge",
                default = "85",
                options = [
                    schema.Option(display = "Full Throttle", value = "70"),
                    schema.Option(display = "Classic", value = "85"),
                    schema.Option(display = "Cruise", value = "110"),
                ],
            ),
        ],
    )
