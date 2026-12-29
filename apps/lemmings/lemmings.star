"""
Applet: Lemmings
Summary: Classic Amiga Lemmings scene
Description: Lemmings dropping from an opening trapdoor, parachuting with yellow umbrellas, marching past a blocker and digger into a flickering-torch exit gate.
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
load("images/sprite_48.png", SPRITE_48_ASSET = "file")
load("images/sprite_49.png", SPRITE_49_ASSET = "file")
load("images/sprite_50.png", SPRITE_50_ASSET = "file")
load("images/sprite_51.png", SPRITE_51_ASSET = "file")
load("images/sprite_52.png", SPRITE_52_ASSET = "file")
load("images/sprite_53.png", SPRITE_53_ASSET = "file")
load("images/sprite_54.png", SPRITE_54_ASSET = "file")
load("images/sprite_55.png", SPRITE_55_ASSET = "file")
load("images/sprite_56.png", SPRITE_56_ASSET = "file")
load("images/sprite_57.png", SPRITE_57_ASSET = "file")
load("images/sprite_58.png", SPRITE_58_ASSET = "file")
load("images/sprite_59.png", SPRITE_59_ASSET = "file")
load("images/sprite_60.png", SPRITE_60_ASSET = "file")
load("images/sprite_61.png", SPRITE_61_ASSET = "file")
load("images/sprite_62.png", SPRITE_62_ASSET = "file")
load("images/sprite_63.png", SPRITE_63_ASSET = "file")
load("images/sprite_64.png", SPRITE_64_ASSET = "file")
load("images/sprite_65.png", SPRITE_65_ASSET = "file")
load("images/sprite_66.png", SPRITE_66_ASSET = "file")
load("images/sprite_67.png", SPRITE_67_ASSET = "file")
load("images/sprite_68.png", SPRITE_68_ASSET = "file")
load("images/sprite_69.png", SPRITE_69_ASSET = "file")
load("images/sprite_70.png", SPRITE_70_ASSET = "file")
load("images/sprite_71.png", SPRITE_71_ASSET = "file")
load("render.star", "render")
load("schema.star", "schema")

TERRAIN = SPRITE_00_ASSET.readall()

TRAP = [
    SPRITE_01_ASSET.readall(),
    SPRITE_02_ASSET.readall(),
    SPRITE_03_ASSET.readall(),
    SPRITE_04_ASSET.readall(),
    SPRITE_05_ASSET.readall(),
]
GATE = [
    SPRITE_06_ASSET.readall(),
    SPRITE_07_ASSET.readall(),
    SPRITE_08_ASSET.readall(),
    SPRITE_09_ASSET.readall(),
    SPRITE_10_ASSET.readall(),
    SPRITE_11_ASSET.readall(),
]

WALK = [
    SPRITE_12_ASSET.readall(),
    SPRITE_13_ASSET.readall(),
    SPRITE_14_ASSET.readall(),
    SPRITE_15_ASSET.readall(),
    SPRITE_16_ASSET.readall(),
    SPRITE_17_ASSET.readall(),
    SPRITE_18_ASSET.readall(),
    SPRITE_19_ASSET.readall(),
]
FALL = [
    SPRITE_20_ASSET.readall(),
    SPRITE_21_ASSET.readall(),
    SPRITE_22_ASSET.readall(),
    SPRITE_23_ASSET.readall(),
]
FLOAT = [
    SPRITE_24_ASSET.readall(),
    SPRITE_25_ASSET.readall(),
    SPRITE_26_ASSET.readall(),
    SPRITE_27_ASSET.readall(),
    SPRITE_28_ASSET.readall(),
    SPRITE_29_ASSET.readall(),
    SPRITE_30_ASSET.readall(),
    SPRITE_31_ASSET.readall(),
]
BLOCK = [
    SPRITE_32_ASSET.readall(),
    SPRITE_33_ASSET.readall(),
    SPRITE_34_ASSET.readall(),
    SPRITE_35_ASSET.readall(),
    SPRITE_36_ASSET.readall(),
    SPRITE_37_ASSET.readall(),
    SPRITE_38_ASSET.readall(),
    SPRITE_39_ASSET.readall(),
]
DIG = [
    SPRITE_40_ASSET.readall(),
    SPRITE_41_ASSET.readall(),
    SPRITE_42_ASSET.readall(),
    SPRITE_43_ASSET.readall(),
    SPRITE_44_ASSET.readall(),
    SPRITE_45_ASSET.readall(),
    SPRITE_46_ASSET.readall(),
    SPRITE_47_ASSET.readall(),
]
EXIT = [
    SPRITE_48_ASSET.readall(),
    SPRITE_49_ASSET.readall(),
    SPRITE_50_ASSET.readall(),
    SPRITE_51_ASSET.readall(),
    SPRITE_52_ASSET.readall(),
    SPRITE_53_ASSET.readall(),
    SPRITE_54_ASSET.readall(),
    SPRITE_55_ASSET.readall(),
]
OHNO = [
    SPRITE_56_ASSET.readall(),
    SPRITE_57_ASSET.readall(),
    SPRITE_58_ASSET.readall(),
    SPRITE_59_ASSET.readall(),
    SPRITE_60_ASSET.readall(),
    SPRITE_61_ASSET.readall(),
    SPRITE_62_ASSET.readall(),
    SPRITE_63_ASSET.readall(),
]
POP = [
    SPRITE_64_ASSET.readall(),
    SPRITE_65_ASSET.readall(),
    SPRITE_66_ASSET.readall(),
    SPRITE_67_ASSET.readall(),
    SPRITE_68_ASSET.readall(),
    SPRITE_69_ASSET.readall(),
    SPRITE_70_ASSET.readall(),
    SPRITE_71_ASSET.readall(),
]

NUM_FRAMES = 96

def place(x, y, child):
    return render.Padding(
        pad = (x, y, 0, 0),
        child = child,
    )

def main(config):
    nuke_finale = config.bool("nuke_finale", True)
    show_digger = config.bool("show_digger", True)
    speed_ms = int(config.get("speed_ms", "90"))

    frames = []
    for f in range(NUM_FRAMES):
        layers = [
            render.Image(src = TERRAIN, width = 64, height = 32),
            # Real Amiga Stone Arch Exit Gate with 6-frame flickering twin torches!
            place(42, 13, render.Image(src = GATE[(f // 2) % 6], width = 22, height = 14)),
        ]

        # Real Amiga Opening Trapdoor at top-left (opens on frames 0..4, stays open!)
        trap_idx = f if f < 5 else 4
        layers.append(place(4, 0, render.Image(src = TRAP[trap_idx], width = 20, height = 10)))

        # Real Amiga Digger scooping into the lower-left dirt mound!
        if show_digger:
            layers.append(place(0, 12, render.Image(src = DIG[f % 8], width = 16, height = 14)))

        # Real Amiga Blocker guarding the left edge of the upper cliff!
        if nuke_finale and f >= 76:
            if f < 88:
                # "OH NO!" hands-on-head animation (frames 76..87)
                oh_idx = min(7, (f - 76) * 8 // 12)
                layers.append(place(-2, 6, render.Image(src = OHNO[oh_idx], width = 16, height = 10)))
            else:
                # POP! Iconic blue/green/skin confetti burst (frames 88..95)
                layers.append(place(-2, 6, render.Image(src = POP[f - 88], width = 16, height = 10)))
        else:
            layers.append(place(-2, 6, render.Image(src = BLOCK[(f // 2) % 8], width = 16, height = 10)))

        # 3 Staggered Active Lemmings (offset by 32 frames -> exact seamless 96-frame loop!)
        for offset in (0, 32, 64):
            p = (f + offset) % NUM_FRAMES
            if p < 5:
                # Dropping out of Trapdoor onto upper cliff (y=2..6)
                ly = 2 + p
                layers.append(place(7, ly, render.Image(src = FALL[p % 4], width = 16, height = 10)))
            elif p < 15:
                # Marching right across upper grassy cliff (x=7..16, y=6)
                lx = 7 + (p - 5)
                layers.append(place(lx, 6, render.Image(src = WALK[p % 8], width = 16, height = 10)))
            elif p < 19:
                # Leaping off cliff & popping open yellow umbrella!
                step = p - 15
                lx = 17 + (step // 2)
                ly = 1 + step  # 16x16 sprite -> feet at ly+16 = 17..20
                layers.append(place(lx, ly, render.Image(src = FLOAT[step], width = 16, height = 16)))
            elif p < 28:
                # Parachuting gently down under bright yellow umbrella onto lower grass!
                step = p - 19
                ly = 5 + ((step * 6) // 8)  # 5..11 -> feet land right on y=27!
                layers.append(place(19, ly, render.Image(src = FLOAT[4 + (step % 4)], width = 16, height = 16)))
            elif p < 55:
                # Marching across lower grassy floor toward Stone Exit Gate (x=19..45, y=17)
                lx = 19 + (p - 28)
                layers.append(place(lx, 17, render.Image(src = WALK[p % 8], width = 16, height = 10)))
            elif p < 63:
                # YIPPEE! Entering the flickering Stone Arch Exit Gate (x=45, y=14 -> feet at y=27)
                layers.append(place(45, 14, render.Image(src = EXIT[p - 55], width = 16, height = 13)))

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
            schema.Toggle(
                id = "nuke_finale",
                name = "Nuke Finale (Oh No!)",
                desc = "Blocker pops into pixel confetti at the end of each loop",
                icon = "bomb",
                default = True,
            ),
            schema.Toggle(
                id = "show_digger",
                name = "Show Digger",
                desc = "Keep a digging Lemming busy on the lower-left dirt mound",
                icon = "personDigging",
                default = True,
            ),
            schema.Dropdown(
                id = "speed_ms",
                name = "March Speed",
                desc = "Animation frame delay in milliseconds",
                icon = "gauge",
                default = "90",
                options = [
                    schema.Option(display = "Fast Forward", value = "65"),
                    schema.Option(display = "Classic Amiga", value = "90"),
                    schema.Option(display = "Relaxed", value = "115"),
                ],
            ),
        ],
    )
